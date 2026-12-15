# Read a Qualtrics numeric CSV export, apply the pre-registered exclusions in order, and
# return analysis-ready data. Sourced by 02_clean.R; the entry point is clean_qualtrics().
#
# EXCLUSIONS follows the decisions of 14 Dec 2026 (Cameron #16-#21), applied in this order:
#   reCAPTCHA -> duplicates -> attention -> strawberry (LLM check) -> at least one pair.
# Unfinished responses are kept (missing = NA); the speeder rule is gone (post-treatment).
#
# Why the order matters: each line of the exclusion log counts who is left after that
# step, so the order decides which rule a response is charged to. It also changes one
# cutoff: the strawberry time limit is a multiple of the median time of the people still
# in the sample.
# The order and the median rule are stated in the pre-registration (exclusions section).

EXCLUSIONS <- list(
  recaptcha = 0.5,         # drop Q_RecaptchaStatus == "complete" & Q_RecaptchaScore < this.
                           # A reCAPTCHA load error sets the score to 1, so status is checked.
                           # NULL to switch off. Confirm with a preview that it is set
                           # before the first question (#17).
  duplicates = TRUE,       # drop Q_DuplicateRespondent == "true" and repeat Prolific IDs,
                           # keeping the first response (#18). RelevantID was deprecated
                           # by Qualtrics on 30 June 2025.
  attention = "either",    # exclude on failing EITHER pre-treatment check (#19);
                           # "both" = exclude only if both failed; "none"
  strawberry = 4,          # LLM check (#21): drop a wrong answer, or page-submit time
                           # > this x median. The fields come from derive_strawberry().
  min_pairs = 1            # analyse anyone with >= this many human-AI trust pairs (#16)
)

# ---- 1. Read the export ----------------------------------------------------------
# Row 1 holds the export tags (column names); rows 2 and 3 (question text, ImportId) are
# skipped. Every column is read as text; later steps convert what they need.
read_qualtrics <- function(path) {
  hdr <- names(readr::read_csv(path, n_max = 0, show_col_types = FALSE))
  readr::read_csv(path, skip = 3, col_names = hdr, show_col_types = FALSE,
                  col_types = readr::cols(.default = "c"))
}

# ---- 2. Exclusions, in pre-registered order ---------------------------------------
# The LLM check (build_qsf.py, page "LLM check") exports two raw fields: `strawberry`, the
# typed one-word answer, and the page timer `strawberry_t`, which Qualtrics exports as
# four columns; we use "strawberry_t_Page Submit" (seconds on the page before Next).
# derive_strawberry() turns them into the two fields the exclusion step uses:
#   strawberry_correct: 1 if the answer matches STRAWBERRY_ANSWER (case and spaces
#                       ignored), else 0; an empty answer counts as wrong.
#   strawberry_time:    the page-submit time in seconds.
# TODO: STRAWBERRY_ANSWER is a placeholder until Cameron / Tom send the item and its
# accepted answers.
STRAWBERRY_ANSWER <- "^strawberr(y|ies)$"
derive_strawberry <- function(d) {
  if (!"strawberry_correct" %in% names(d) && "strawberry" %in% names(d))
    d$strawberry_correct <- as.integer(grepl(STRAWBERRY_ANSWER,
                                             tolower(trimws(coalesce(d$strawberry, "")))))
  if (!"strawberry_time" %in% names(d) && "strawberry_t_Page Submit" %in% names(d))
    d$strawberry_time <- d[["strawberry_t_Page Submit"]]
  d
}

# Number of professions with both a human and an AI trust rating, per response.
n_pairs <- function(d) {
  h <- grep("^H_trust_", names(d), value = TRUE)
  a <- sub("^H_", "A_", h)
  a <- a[a %in% names(d)]; h <- sub("^A_", "H_", a)
  rowSums(!is.na(as.matrix(d[, h])) & !is.na(as.matrix(d[, a])))
}

# Applies each rule that is switched on in `rules`, in the order above. Returns
# list(data = the responses kept, log = responses left after each step).
apply_exclusions <- function(raw, rules = EXCLUSIONS) {
  d <- derive_strawberry(raw) |>
    mutate(across(any_of(c("Finished", "Q_RecaptchaScore", "attn_1", "attn_2",
                           "strawberry_correct", "strawberry_time")), as.numeric))
  log <- tibble(step = "Responses received", n = nrow(d))
  step <- function(d, label, keep) {
    keep[is.na(keep)] <- FALSE
    out <- d[keep, ]
    log <<- bind_rows(log, tibble(step = label, n = nrow(out)))
    out
  }
  if (!is.null(rules$recaptcha))
    d <- step(d, sprintf("reCAPTCHA: not (status complete and score < %.1f)", rules$recaptcha),
              !(d$Q_RecaptchaStatus %in% "complete" & d$Q_RecaptchaScore < rules$recaptcha))
  if (isTRUE(rules$duplicates)) {
    d <- d |> arrange(StartDate)
    first <- !duplicated(d$PROLIFIC_PID) & !(d$Q_DuplicateRespondent %in% "true")
    d <- step(d, "First response per Prolific ID, not a Qualtrics duplicate", first)
  }
  pass1 <- d$attn_1 %in% 1          # "Strongly disagree" (build_qsf.py attn_1)
  pass2 <- d$attn_2 %in% c(1, 2)    # Strongly disagree / Disagree (Atlantic item, now pre-treatment)
  if (rules$attention == "either") d <- step(d, "Passed both attention checks", pass1 & pass2)
  if (rules$attention == "both") d <- step(d, "Passed at least one attention check", pass1 | pass2)
  if (!is.null(rules$strawberry)) {
    cutoff <- median(d$strawberry_time, na.rm = TRUE) * rules$strawberry
    d <- step(d, sprintf("Strawberry check: correct and time <= %gx median (%.1f s)",
                         rules$strawberry, cutoff),
              d$strawberry_correct %in% 1 & d$strawberry_time <= cutoff)
  }
  d <- step(d, sprintf("At least %d human-AI trust pair(s)", rules$min_pairs),
            n_pairs(d) >= rules$min_pairs)
  list(data = d, log = log)
}

# ---- 3. One row per participant: order conditions and covariates --------------------
# 0-10 items: export codes 1..11 are 0..10; 12 "Don't know" and 13 "Prefer not to say"
# become missing (the pre-registration's -98 / -99).
zero_ten <- function(x) { x <- as.numeric(x); ifelse(x >= 1 & x <= 11, x - 1, NA) }
z <- function(x) as.numeric(scale(x))

# One row per participant: the randomised order conditions (1/0), finished, and the
# covariates on their analysis scales. aias_z is the H3 moderator.
participant_table <- function(d) {
  num <- function(x) as.numeric(x)
  crt_right <- list(c("second", "2nd", "2"), c("8", "eight"), c("emily"))
  crt <- sapply(1:3, function(k)
    tolower(trimws(d[[paste0("crt_", k)]])) %in% crt_right[[k]])
  tibble(
    pid = d$PROLIFIC_PID,
    human_first = as.integer(d$human_first %in% "1"),
    choice_first = as.integer(d$choice_first %in% "1"),
    attr_first = as.integer(d$attr_first %in% "1"),
    finished = as.integer(as.numeric(d$Finished) %in% 1),
    aias = rowMeans(sapply(paste0("aias_", 1:4), function(v) num(d[[v]]))),
    ai_trust = num(d$ai_trust), ai_use = num(d$ai_use), ai_know = num(d$ai_know),
    left_right = zero_ten(d$left_right), pol_attention = zero_ten(d$pol_attention),
    social_trust = zero_ten(d$social_trust),
    inst_trust = rowMeans(sapply(c("trust_gov", "trust_nhs", "trust_media", "trust_scientists"),
                                 function(v) zero_ten(d[[v]]))),
    # vaccines: 1 Strongly agree ... 5 Strongly disagree, 3 "Do not know" -> NA; higher = pro
    vax = rowMeans(sapply(c("vax_safe", "vax_children"), function(v) {
      x <- num(d[[v]]); c(2, 1, NA, -1, -2)[x] })),
    tax_spend = zero_ten(d$tax_spend),
    cmq = rowMeans(sapply(paste0("cmq_", 1:5), function(v) num(d[[v]]))),
    crt = rowSums(crt),                        # pre-reg: three CRT items
    proximity = d$proximity
  ) |>
    mutate(aias_z = z(aias))   # standardised on the analysed sample (pre-reg)
}

# ---- 4. Long format for the models -------------------------------------------------
# Long ratings: one row per participant x profession x side (human = 1, AI persona = 0),
# with trust, help, the Ipsos item, the participant's attribute ratings for that
# profession and their participant_table() columns. This is the table every model uses.
ratings_long <- function(d, people) {
  cols <- grep("^(H|A)_(trust|help|ipsos)_", names(d), value = TRUE)
  d |>
    select(pid = PROLIFIC_PID, all_of(cols)) |>
    pivot_longer(-pid, names_to = c("side", "item", "profession"),
                 names_pattern = "^(H|A)_(trust|help|ipsos)_(.+)$") |>
    mutate(value = as.numeric(value)) |>
    pivot_wider(names_from = item, values_from = value) |>
    mutate(human = as.integer(side == "H"),
           ipsos_yes = case_when(ipsos == 1 ~ 1L, ipsos == 2 ~ 0L, TRUE ~ NA_integer_)) |>
    select(pid, profession, human, trust, help, ipsos_yes, ipsos_dk = ipsos) |>
    mutate(ipsos_dk = as.integer(ipsos_dk == 3)) |>
    left_join(attributes_long(d), by = c("pid", "profession")) |>
    left_join(proximity_long(d), by = c("pid", "profession")) |>
    left_join(people, by = "pid") |>
    # close = 1 if the participant ticked this profession in the proximity question,
    # 0 if they answered it without ticking this one, NA if they skipped the question
    mutate(close = ifelse(is.na(proximity), NA_integer_, coalesce(close, 0L)))
}

# One row per participant x profession they ticked in the proximity question (they, or
# someone in their close family, works or worked in it). Positions map to PROXIMITY_TAGS;
# the last position, "None of these", maps to no profession.
proximity_long <- function(d) {
  d |> select(pid = PROLIFIC_PID, proximity) |>
    filter(!is.na(proximity)) |>
    separate_rows(proximity, sep = ",") |>
    mutate(profession = PROXIMITY_TAGS[as.integer(proximity)], close = 1L) |>
    filter(!is.na(profession)) |>
    select(pid, profession, close)
}

# One row per participant x profession, one column per attribute (attr_si, ...).
# The pattern also accepts warm, comp and pers, which the v4 survey no longer asks.
attributes_long <- function(d) {
  cols <- grep("^attr_(si|warm|comp|obj|pers)_", names(d), value = TRUE)
  d |> select(pid = PROLIFIC_PID, all_of(cols)) |>
    pivot_longer(-pid, names_to = c("a", "profession"),
                 names_pattern = "^(attr_[a-z]+)_(.+)$") |>
    mutate(value = as.numeric(value)) |>
    pivot_wider(names_from = a, values_from = value)
}

# One row per participant x profession: chose_human = 1 if they would rather ask the
# human, 0 if the AI persona.
choices_long <- function(d) {
  d |>
    select(pid = PROLIFIC_PID, starts_with("choice_")) |>
    # choice_first and choice_done are flow flags (build_qsf.py), not professions
    select(-any_of(c("choice_first", "choice_done"))) |>
    pivot_longer(-pid, names_to = "profession", names_prefix = "choice_",
                 values_to = "choice") |>
    mutate(chose_human = as.integer(as.numeric(choice) == 1)) |>
    select(-choice)
}

# ---- 5. Entry point ---------------------------------------------------------------
# Every exclusion rule switched off: for the pre-registered robustness check that refits
# the H1 model with no exclusions.
NO_EXCLUSIONS <- list(recaptcha = NULL, duplicates = FALSE, attention = "none",
                      strawberry = NULL, min_pairs = 0)

# Read, exclude, reshape. Returns the list that 02_clean.R saves as *_clean.rds.
# ratings_no_exclusions holds every response received, for the robustness check; repeat
# Prolific IDs are made unique there so each response stays a separate participant.
clean_qualtrics <- function(path, rules = EXCLUSIONS) {
  raw <- read_qualtrics(path)
  ex <- apply_exclusions(raw, rules)
  people <- participant_table(ex$data)
  all <- apply_exclusions(raw, NO_EXCLUSIONS)$data |>
    mutate(PROLIFIC_PID = make.unique(coalesce(PROLIFIC_PID, "missing")))
  list(ratings = ratings_long(ex$data, people),
       choices = choices_long(ex$data) |> left_join(people, by = "pid"),
       people = people, exclusion_log = ex$log,
       ratings_no_exclusions = ratings_long(all, participant_table(all)))
}
