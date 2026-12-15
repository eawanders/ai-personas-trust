# Read a Qualtrics numeric CSV export, apply the pre-registered exclusions in order, and
# return analysis-ready data.
#
# EXCLUSIONS follows the decisions of 14 Dec 2026 (Cameron #16-#21), applied in this order:
#   reCAPTCHA -> duplicates -> attention -> strawberry (LLM check) -> at least one pair.
# Unfinished responses are kept (missing = NA); the speeder rule is gone (post-treatment).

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
                           # > this x median. TODO: item wording pending (Cameron / Tom);
                           # strawberry_correct must then be derived from the answer.
  min_pairs = 1            # analyse anyone with >= this many human-AI trust pairs (#16)
)

read_qualtrics <- function(path) {
  hdr <- names(readr::read_csv(path, n_max = 0, show_col_types = FALSE))
  readr::read_csv(path, skip = 3, col_names = hdr, show_col_types = FALSE,
                  col_types = readr::cols(.default = "c"))
}

# number of professions with both a human and an AI trust rating
n_pairs <- function(d) {
  h <- grep("^H_trust_", names(d), value = TRUE)
  a <- sub("^H_", "A_", h)
  a <- a[a %in% names(d)]; h <- sub("^A_", "H_", a)
  rowSums(!is.na(as.matrix(d[, h])) & !is.na(as.matrix(d[, a])))
}

apply_exclusions <- function(raw, rules = EXCLUSIONS) {
  d <- raw |>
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

# 0-10 items: export codes 1..11 are 0..10; 12 "Don't know" and 13 "Prefer not to say"
# become missing (the pre-registration's -98 / -99).
zero_ten <- function(x) { x <- as.numeric(x); ifelse(x >= 1 & x <= 11, x - 1, NA) }
z <- function(x) as.numeric(scale(x))

participant_table <- function(d) {
  num <- function(x) as.numeric(x)
  crt_right <- list(c("second", "2nd", "2"), c("8", "eight"), c("emily"), c("0", "none", "zero"))
  crt <- sapply(1:4, function(k)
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
    crt = rowSums(crt[, 1:3, drop = FALSE]),   # pre-reg: three CRT items
    proximity = d$proximity
  ) |>
    mutate(aias_z = z(aias))   # standardised on the analysed sample (pre-reg)
}

# Long ratings: one row per participant x source x side.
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
    left_join(people, by = "pid")
}

# One row per participant x profession, one column per attribute (attr_si, ...).
attributes_long <- function(d) {
  cols <- grep("^attr_(si|warm|comp|obj|pers)_", names(d), value = TRUE)
  d |> select(pid = PROLIFIC_PID, all_of(cols)) |>
    pivot_longer(-pid, names_to = c("a", "profession"),
                 names_pattern = "^(attr_[a-z]+)_(.+)$") |>
    mutate(value = as.numeric(value)) |>
    pivot_wider(names_from = a, values_from = value)
}

choices_long <- function(d) {
  d |>
    select(pid = PROLIFIC_PID, starts_with("choice_")) |>
    select(-any_of("choice_first")) |>
    pivot_longer(-pid, names_to = "profession", names_prefix = "choice_",
                 values_to = "choice") |>
    mutate(chose_human = as.integer(as.numeric(choice) == 1)) |>
    select(-choice)
}

clean_qualtrics <- function(path, rules = EXCLUSIONS) {
  ex <- apply_exclusions(read_qualtrics(path), rules)
  people <- participant_table(ex$data)
  list(ratings = ratings_long(ex$data, people),
       choices = choices_long(ex$data) |> left_join(people, by = "pid"),
       people = people, exclusion_log = ex$log)
}
