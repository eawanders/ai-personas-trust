# Step 4 of 5: secondary and exploratory analyses, plus the robustness checks Cameron
# suggested. None of these decides H1-H4; they test how far the confirmatory results hold
# up, and describe the data further. All model functions are in code/R/models.R.
#
# Reads:  <stem>_clean.rds from 02_clean.R.
# Writes: every result table to stdout, and <stem>_secondary.rds (a named list).
#
#   Rscript code/04_secondary_exploratory.R <path to *_clean.rds>
source("code/R/config.R"); source("code/R/models.R")

path <- commandArgs(trailingOnly = TRUE)[1]
d <- readRDS(path)
r <- d$ratings
res <- list()

# ---- 1. Robustness of H1 (Cameron 14) ----
# Does the average gap survive treating professions as a random sample (crossed random
# effects), and with standard errors clustered by profession?
res$h1_crossed <- coef_row(fit_h1_crossed(r), "human")
res$h1_cluster_robust <- h1_cluster_robust(r)
# The H1 model on every response received, with no exclusion applied (pre-registered).
res$h1_no_exclusions <- h1_result(fit_h1(d$ratings_no_exclusions))

# ---- 2. Other outcomes (Cameron 15): help/harm and the human-or-AI choice ----
# help_h1: the H1 model on the 7-point help/harm item. choice: does a participant's own
# gap for a profession predict choosing the human?
res$help_h1 <- h1_result(fit_h1(r, dv = "help"))
res$choice <- {
  f <- fit_choice(r, d$choices)
  s <- summary(f)$coefficients
  tibble(term = c("gap", "choice_first"), estimate = s[c("gap", "choice_first"), 1],
         se = s[c("gap", "choice_first"), 2], p = s[c("gap", "choice_first"), 4])
}
res$choice_share <- d$choices |> filter(profession != "ordinary") |>
  group_by(profession) |> summarise(share_human = mean(chose_human, na.rm = TRUE))

# ---- 3. Ipsos benchmark ----
# Share of participants who would trust each human profession to tell the truth (the
# Ipsos yes/no item), next to the Ipsos Veracity Index 2025 figure. "Don't know" stays in
# the denominator. The item is cut in v5 (survey/v5_cuts.md); this runs if it returns.
if ("ipsos_yes" %in% names(r)) {
  res$ipsos <- r |> filter(human == 1) |> group_by(profession) |>
    summarise(pilot_yes = mean(ipsos_yes %in% 1)) |>
    left_join(PROFESSIONS |> select(profession = tag, ipsos), by = "profession")
} else message("Ipsos benchmark skipped: the data have no Ipsos yes/no item (cut in v5)")

# ---- 4. Exploratory: the gap profession by profession, and other moderators ----
res$per_profession <- per_profession_tests(r)
corr <- human_ai_correlation(r)     # Cameron's r regression
res$correlation_by_profession <- corr$by_profession
res$correlation_slope <- corr$slope
# Each moderator is standardised and tested like H3; Holm-corrected across those tested
# (seven in v5). v5 cut vax, tax_spend, cmq and crt (survey/v5_cuts.md); add a name back
# here if its item returns. A moderator that is not in the data is skipped.
mods <- c("ai_use", "ai_trust", "ai_know", "left_right", "pol_attention", "social_trust",
          "inst_trust")
if (length(setdiff(mods, names(r))) > 0)
  message("Moderators skipped (not in the data): ", paste(setdiff(mods, names(r)), collapse = ", "))
mods <- intersect(mods, names(r))
r_z <- r |> mutate(across(all_of(mods), ~ as.numeric(scale(.x)), .names = "{.col}_z"))
res$moderators <- bind_rows(lapply(mods, function(m) {
  v <- paste0(m, "_z")
  moderator_result(fit_moderator(r_z, v), v)
})) |> mutate(p_holm = p.adjust(p, "holm"))
# Proximity: is the gap different for a profession the participant, or their close
# family, works in? Tested on its own. The question is cut in v5; this runs if it returns.
if ("close" %in% names(r)) {
  res$proximity <- coef_row(fit_proximity(r), "human:close") |>
    mutate(n_close_pairs = sum(r$close %in% 1 & r$human == 1 & r$profession != "ordinary"))
} else message("Proximity test skipped: the data have no proximity question (cut in v5)")

# ---- 5. Profession attributes: H4 again, and fact vs taste ----
# Objectivity is the fact-vs-taste test, tested alone. Warmth and competence are
# exploratory, Holm-corrected among themselves (ATTRIBUTES in models.R; need for
# personalisation is cut in v5 and joins them if it returns).
res$attributes <- h4_and_exploratory_attributes(r)
res$fact_taste <- res$attributes |> filter(attribute == "objectivity")

# ---- 6. Checks on attribute position (before or after the trust ratings) ----
# Priming: do trust ratings (or the gap) differ when attributes come first?
res$priming <- priming_result(fit_priming(r))
# Rationalisation: do attribute ratings differ by position, and does the
# self-interest-gap link differ by position?
res$rationalisation_levels <- rationalisation_levels(r)
res$rationalisation_link <- rationalisation_link(r, "si")

# ---- 7. Dropout and H2 link sensitivity ----
# Dropout by block order (#16): share of analysed participants who did not finish
res$dropout <- d$people |> group_by(human_first, choice_first, attr_first) |>
  summarise(n = n(), unfinished = mean(finished == 0), .groups = "drop")
# H2 link sensitivity: logit instead of probit
res$h2_logit <- fit_h2_twostage(r, link = "logit")

# ---- 8. Order contamination: does seeing the AI block first change the gap? ----
# First on participants who made the choice after both rating blocks (choice_first == 0),
# then on everyone.
res$order <- bind_rows(
  coef_row(fit_order(r, restrict = TRUE), "human:ai_first") |> mutate(sample = "choice last"),
  coef_row(fit_order(r, restrict = FALSE), "human:ai_first") |> mutate(sample = "full"))

# ---- 9. Print and save ----
for (nm in names(res)) { cat("\n==", nm, "==\n"); print(res[[nm]], n = 30) }
saveRDS(res, sub("_clean\\.rds$", "_secondary.rds", path))
