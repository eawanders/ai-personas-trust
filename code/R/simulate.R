# Synthetic data: the fake participants that stand in for real data until they arrive.
# Sourced by 01_simulate_data.R and the power scripts; reads and writes nothing itself
# except through write_qualtrics_csv().
#
# How a rating is made: each rating is a latent normal score cut into the 1-5 categories.
#   latent = profession's human mean + participant's own trust level
#            + attitude-to-AI, attribute and priming effects
#            - (AI persona rows only) the gap: profession gap + participant's own gap
#              - h3 x AI attitude - h4 x own self-interest deviation
#            + noise
# The cut points are in config.R (SIM_DEFAULTS$cuts).
#
# Two outputs:
#   simulate_long():   analysed ratings in long format, fast. Used by the power grid.
#   to_qualtrics():    the same people as a Qualtrics numeric CSV export (three header
#                      rows, v3 export tags plus the v4 additions: attr_*, attr_first,
#                      strawberry_*, Q_RecaptchaStatus, Q_DuplicateRespondent), with
#                      unfinished, duplicate, inattentive and slow-strawberry responses,
#                      so 02_clean.R is tested on the real format.
# Every number that drives the fake effects is in config.R. The fake data show whether
# the analyses work and how precise they are under assumed effects. They do not show
# what the real effects are.

# ---- 1. Profession-level truth ------------------------------------------------

# Ipsos share (0-1) for each profession tag; musicians get the assumed figure.
ipsos_of <- function(tags) {
  p <- PROFESSIONS$ipsos[match(tags, PROFESSIONS$tag)]
  names(p) <- tags
  miss <- is.na(p)
  p[miss] <- ASSUMED_IPSOS[tags[miss]]
  stopifnot(!anyNA(p))
  p / 100
}

# Latent score -> category 1, 2, ...: the number of cut points below x, plus 1.
cut_latent <- function(x, cuts) findInterval(x, cuts) + 1L

# Profession-level truth: latent human and AI means and the true gap.
# mu_h is set so that P(rating >= 3) equals the profession's Ipsos share.
# gap = g0 + g1 x (centred human mean) + profession noise, so g1 > 0 plants the H2 effect.
profession_truth <- function(tags, prm, seed = NULL) {
  if (!is.null(seed)) set.seed(seed)
  sd_h <- sqrt(prm$sd_intercept^2 + prm$sd_resid^2)
  mu_h <- qnorm(ipsos_of(tags)) * sd_h + prm$cuts[2]     # P(rating >= 3) = Ipsos share
  centred <- mu_h - mean(mu_h[tags != "ordinary"])
  gap <- prm$g0 + prm$g1 * centred + rnorm(length(tags), 0, prm$sd_gap_prof)
  tibble(profession = tags, mu_h = mu_h, gap = gap, mu_a = mu_h - gap)
}

# ---- 2. Ratings in long format (simulate_long) ----------------------------------
# One row per participant x profession x side (human = 1, AI persona = 0), with trust,
# help/harm, the Ipsos yes/no item, the latent score and the attribute ratings.
# tags: professions to rate (the "ordinary" baseline pair is added if include_baseline).
# Returns list(ratings, people, truth). people holds each participant's random effects
# and randomised order conditions; truth is profession_truth().
simulate_long <- function(tags, n, prm, include_baseline = TRUE, seed = NULL) {
  if (!is.null(seed)) set.seed(seed)
  if (include_baseline) tags <- unique(c(tags, "ordinary"))
  truth <- profession_truth(tags, prm)

  people <- tibble(
    pid = sprintf("P%05d", seq_len(n)),
    u0 = rnorm(n, 0, prm$sd_intercept),
    u_gap = rnorm(n, 0, prm$sd_gap),
    ai_att = rnorm(n),                         # latent attitude to AI (true moderator)
    human_first = rbinom(n, 1, 0.5),
    choice_first = rbinom(n, 1, 0.5),
    attr_first = rbinom(n, 1, 0.5)
  )
  attrs <- simulate_attributes(people$pid, truth, prm)

  grid <- tidyr::expand_grid(pid = people$pid, profession = tags, human = c(1L, 0L)) |>
    left_join(people, by = "pid") |>
    left_join(truth, by = "profession") |>
    left_join(attrs$latent_dev, by = c("pid", "profession"))

  # AI attitude raises every rating a little (main effect) and AI ratings by h3 more,
  # so the gap shrinks by h3 per SD (H3). AI ratings also carry the profession's gap
  # and the participant's own gap. A participant's own view that a profession is
  # self-interested lowers both ratings (attr_main) and raises the AI rating by h4 (H4).
  ai_shift <- with(grid, -(gap + u_gap) + prm$h3 * ai_att + prm$h4 * dev_si)
  latent <- with(grid, mu_h + u0 + prm$ai_attitude_main * ai_att +
                   prm$attr_main * dev_si + prm$attr_main_other * (dev_warm + dev_comp) +
                   prm$priming * attr_first +
                   ifelse(human == 1, 0, ai_shift) + rnorm(nrow(grid), 0, prm$sd_resid))
  grid$latent <- latent
  grid$trust <- cut_latent(latent, prm$cuts)
  # help/harm (7-point) and the Ipsos yes/no item follow the same latent score with noise
  grid$help <- pmin(pmax(round(4 + 1.2 * (latent - prm$cuts[2]) + rnorm(nrow(grid), 0, 1)), 1), 7)
  grid$ipsos_yes <- as.integer(latent + rnorm(nrow(grid), 0, 0.5) > prm$cuts[2])

  list(ratings = grid |> select(pid, profession, human, trust, help, ipsos_yes, latent) |>
         left_join(attrs$ratings, by = c("pid", "profession")),
       people = people, truth = truth)
}

# Attribute ratings (1-5) for every participant x profession. latent_dev holds the
# standardised person x profession deviations that drive the trust ratings.
# Each attribute: profession level (attr_load x standardised human trust + noise)
# + participant level + participant x profession deviation, cut at attr_cuts.
simulate_attributes <- function(pids, truth, prm) {
  zt <- as.numeric(scale(truth$mu_h))
  g <- tidyr::expand_grid(pid = pids, profession = truth$profession)
  rat <- g; dev <- g
  for (a in names(prm$attr_load)) {
    mu <- prm$attr_load[[a]] * zt + rnorm(nrow(truth), 0, prm$sd_attr_prof)
    person <- rnorm(length(pids), 0, prm$sd_attr_person)
    e <- rnorm(nrow(g), 0, prm$sd_attr_dev)
    lat <- mu[match(g$profession, truth$profession)] + person[match(g$pid, pids)] + e
    rat[[paste0("attr_", a)]] <- cut_latent(lat, prm$attr_cuts)
    dev[[paste0("dev_", a)]] <- e / prm$sd_attr_dev
  }
  list(ratings = rat, latent_dev = dev)
}

# ---- 3. Qualtrics-format export -----------------------------------------------

AGREE_4_N <- 4
# One row per participant: everything in the export that is not a profession rating
# (Prolific ID, reCAPTCHA, strawberry check, order conditions, covariates, attention
# checks), in Qualtrics export codes. AIAS-4 and ai_trust follow the latent AI attitude;
# the other covariates are pure noise.
qualtrics_people <- function(people, prm) {
  n <- nrow(people)
  z <- people$ai_att
  clamp <- function(x, lo, hi) pmin(pmax(round(x), lo), hi)
  aias <- sapply(1:4, function(k) clamp(5.5 + 1.8 * z + rnorm(n, 0, 1.2), 1, 10))
  colnames(aias) <- paste0("aias_", 1:4)
  cmq <- sapply(1:5, function(k) clamp(4.5 + rnorm(n, 0, 1.5), 1, 7))
  colnames(cmq) <- paste0("cmq_", 1:5)
  attn_ok <- runif(n) > prm$p_attn_fail
  crt_right <- c("second", "8", "Emily", "0")
  crt_wrong <- c("first", "7", "June", "27")
  crt <- sapply(1:3, function(k) ifelse(runif(n) < 0.55, crt_right[k], crt_wrong[k]))
  colnames(crt) <- paste0("crt_", 1:3)   # the survey asks three CRT questions
  # strawberry: LLM-check placeholder (TODO: item wording from Cameron/Tom). Page-submit
  # time in seconds; a few responses are very slow or answer wrongly.
  straw_time <- round(rlnorm(n, log(12), 0.4), 1)
  slow <- runif(n) < prm$p_strawberry_slow
  straw_time[slow] <- round(straw_time[slow] * runif(sum(slow), 5, 10), 1)
  recap_ok <- runif(n) > prm$p_recaptcha_error
  tibble(
    PROLIFIC_PID = people$pid,
    Duration = round(rlnorm(n, log(780), 0.35)),          # v3 assumption; not used
    Q_RecaptchaStatus = ifelse(recap_ok, "complete", "error"),
    Q_RecaptchaScore = ifelse(recap_ok, round(pmin(1, rbeta(n, 9, 1)), 1), 1),
    # raw fields, as the real export has them; clean.R derives correct / time
    strawberry = ifelse(runif(n) > prm$p_strawberry_wrong, "Strawberry", "apple"),
    `strawberry_t_Page Submit` = straw_time,
    human_first = ifelse(people$human_first == 1, "1", ""),
    choice_first = ifelse(people$choice_first == 1, "1", ""),
    attr_first = ifelse(people$attr_first == 1, "1", ""),
    # flow flags the real survey sets once each section is done (build_qsf.py)
    human_done = "1", choice_done = "1", attr_done = "1",
    !!!as_tibble(aias),
    ai_trust = clamp(3 + 0.8 * z + rnorm(n), 1, 5),
    ai_use = sample(1:5, n, TRUE),
    ai_know = sample(1:5, n, TRUE),
    left_right = sample(1:11, n, TRUE),                    # export codes 1-11 = 0-10
    pol_attention = sample(1:11, n, TRUE),
    social_trust = sample(1:11, n, TRUE),
    trust_gov = sample(1:11, n, TRUE), trust_nhs = sample(1:11, n, TRUE),
    trust_media = sample(1:11, n, TRUE), trust_scientists = sample(1:11, n, TRUE),
    vax_safe = sample(1:5, n, TRUE), vax_children = sample(1:5, n, TRUE),
    tax_spend = sample(1:11, n, TRUE),
    !!!as_tibble(cmq),
    !!!as_tibble(crt),
    # both checks are pre-treatment in v4 (decision #19)
    attn_1 = ifelse(attn_ok, 1L, sample(2:4, n, TRUE)),    # "Strongly disagree" = 1
    attn_2 = ifelse(runif(n) > prm$p_attn_fail, sample(1:2, n, TRUE), sample(3:4, n, TRUE))
  )
}

# choice: the person picks the human when their human rating beats the AI rating plus noise
simulate_choice <- function(ratings) {
  ratings |>
    select(pid, profession, human, latent) |>
    pivot_wider(names_from = human, values_from = latent, names_prefix = "l") |>
    mutate(choice = ifelse(l1 - l0 + rnorm(n(), 0, 0.7) > 0, 1L, 2L)) |>
    select(pid, profession, choice)
}

# The simulate_long() output as one wide row per response, in the real export's columns,
# plus the problem responses that 02_clean.R must remove. proximity_tags: the
# professions listed in the proximity question.
to_qualtrics <- function(sim, prm, proximity_tags) {
  r <- sim$ratings
  wide <- r |>
    mutate(side = ifelse(human == 1, "H", "A"),
           ipsos = ifelse(ipsos_yes == 1, 1L, ifelse(runif(n()) < 0.08, 3L, 2L))) |>
    select(pid, profession, side, trust, ipsos, help) |>
    pivot_longer(c(trust, ipsos, help), names_to = "item") |>
    filter(!(side == "A" & item == "ipsos")) |>   # Ipsos item: human sources only
    mutate(col = paste(side, item, profession, sep = "_")) |>
    select(pid, col, value) |>
    pivot_wider(names_from = col, values_from = value)
  choice <- simulate_choice(r) |>
    mutate(col = paste0("choice_", profession)) |>
    select(pid, col, choice) |>
    pivot_wider(names_from = col, values_from = choice)
  # attributes: one rating per participant x profession x attribute, e.g. attr_si_nurse.
  # All five attributes are exported, as the v4 survey asks them (build_qsf.py attr_*).
  attrs <- r |> filter(human == 1, profession != "ordinary") |> select(pid, profession, starts_with("attr_")) |>
    pivot_longer(starts_with("attr_"), names_to = "a") |>
    mutate(col = paste(a, profession, sep = "_")) |>
    select(pid, col, value) |>
    pivot_wider(names_from = col, values_from = value)
  n <- nrow(sim$people)
  prox <- vapply(seq_len(n), function(i) {
    hit <- which(runif(length(proximity_tags)) < 0.04)
    if (length(hit) == 0) as.character(length(proximity_tags) + 1) else paste(hit, collapse = ",")
  }, "")

  d <- qualtrics_people(sim$people, prm) |>
    mutate(proximity = prox) |>
    left_join(wide, by = c("PROLIFIC_PID" = "pid")) |>
    left_join(choice, by = c("PROLIFIC_PID" = "pid")) |>
    left_join(attrs, by = c("PROLIFIC_PID" = "pid")) |>
    mutate(Finished = 1L, Progress = 100L, Status = 0L,
           ResponseId = sprintf("R_%015d", seq_len(n)),
           StartDate = format(as.POSIXct("2027-01-10 09:00:00", tz = "UTC") + seq_len(n) * 60,
                              "%Y-%m-%d %H:%M:%S"),
           Q_DuplicateRespondent = "false")

  # unfinished: answered part of the survey, rest missing. A fifth of them stop before
  # any rating (no human-AI pair), the rest lose half their post-treatment answers.
  # Qualtrics RelevantID was deprecated on 30 June 2025; Q_DuplicateRespondent replaces it.
  unf <- sample(n, round(n * prm$p_unfinished))
  rating_cols <- grep("^(H|A)_|^choice_|^attr_(si|warm|comp|obj|pers)_", names(d), value = TRUE)
  d$Finished[unf] <- 0L
  d$Progress[unf] <- sample(20:90, length(unf), TRUE)
  early <- unf[seq_len(length(unf) %/% 5)]
  for (i in unf) d[i, if (i %in% early) rating_cols
                      else sample(rating_cols, length(rating_cols) %/% 2)] <- NA
  # duplicates: a later second attempt from the same Prolific ID
  dup <- sample(setdiff(seq_len(n), unf), round(n * prm$p_duplicate))
  extra <- d[dup, ]
  extra$ResponseId <- sprintf("R_D%014d", seq_along(dup))
  extra$StartDate <- format(as.POSIXct(extra$StartDate, tz = "UTC") + 86400, "%Y-%m-%d %H:%M:%S")
  extra$Q_DuplicateRespondent <- "true"
  bind_rows(d, extra)
}

# Qualtrics CSV: row 1 export tags, row 2 question text, row 3 ImportId JSON.
# Here row 2 repeats the export tag; read_qualtrics() in clean.R skips rows 2 and 3.
write_qualtrics_csv <- function(d, path) {
  dir.create(dirname(path), recursive = TRUE, showWarnings = FALSE)
  hdr2 <- paste0('"', names(d), '"', collapse = ",")
  hdr3 <- paste0('"{""ImportId"":""', names(d), '""}"', collapse = ",")
  body <- readr::format_csv(d, na = "")
  lines <- strsplit(body, "\n", fixed = TRUE)[[1]]
  writeLines(c(lines[1], hdr2, hdr3, lines[-1]), path)
}
