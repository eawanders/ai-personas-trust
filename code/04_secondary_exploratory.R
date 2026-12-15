# Secondary and exploratory analyses, plus the robustness checks Cameron suggested.
#   Rscript code/04_secondary_exploratory.R <path to *_clean.rds>
source("code/R/config.R"); source("code/R/models.R")

path <- commandArgs(trailingOnly = TRUE)[1]
d <- readRDS(path)
r <- d$ratings
res <- list()

# Robustness for H1 (Cameron 14)
res$h1_crossed <- coef_row(fit_h1_crossed(r), "human")
res$h1_cluster_robust <- h1_cluster_robust(r)

# Same model, other outcomes (Cameron 15): help/harm; the choice model is below
res$help_h1 <- h1_result(fit_h1(r, dv = "help"))
res$choice <- {
  f <- fit_choice(r, d$choices)
  s <- summary(f)$coefficients
  tibble(term = c("gap", "choice_first"), estimate = s[c("gap", "choice_first"), 1],
         se = s[c("gap", "choice_first"), 2], p = s[c("gap", "choice_first"), 4])
}
res$choice_share <- d$choices |> filter(profession != "ordinary") |>
  group_by(profession) |> summarise(share_human = mean(chose_human, na.rm = TRUE))

# Ipsos benchmark: share answering "yes", Don't know in the denominator
res$ipsos <- r |> filter(human == 1) |> group_by(profession) |>
  summarise(pilot_yes = mean(ipsos_yes %in% 1)) |>
  left_join(PROFESSIONS |> select(profession = tag, ipsos), by = "profession")

# Exploratory
res$per_profession <- per_profession_tests(r)
corr <- human_ai_correlation(r)     # Cameron's r regression
res$correlation_by_profession <- corr$by_profession
res$correlation_slope <- corr$slope
mods <- c("ai_use", "ai_trust", "ai_know", "left_right", "pol_attention", "social_trust",
          "inst_trust", "vax", "tax_spend", "cmq", "crt")
r_z <- r |> mutate(across(all_of(mods), ~ as.numeric(scale(.x)), .names = "{.col}_z"))
res$moderators <- bind_rows(lapply(mods, function(m) {
  v <- paste0(m, "_z")
  moderator_result(fit_moderator(r_z, v), v)
})) |> mutate(p_holm = p.adjust(p, "holm"))

# Profession attributes: H4 again, objectivity (fact vs taste, alone), the rest Holm-corrected
res$attributes <- h4_and_exploratory_attributes(r)
res$fact_taste <- res$attributes |> filter(attribute == "objectivity")
# Priming: do trust ratings (or the gap) differ when attributes come first?
res$priming <- priming_result(fit_priming(r))
# Rationalisation: do attribute ratings differ by position, and does the
# self-interest-gap link differ by position?
res$rationalisation_levels <- rationalisation_levels(r)
res$rationalisation_link <- rationalisation_link(r, "si")
# Dropout by block order (#16): share of analysed participants who did not finish
res$dropout <- d$people |> group_by(human_first, choice_first, attr_first) |>
  summarise(n = n(), unfinished = mean(finished == 0), .groups = "drop")
# H2 link sensitivity: logit instead of probit
res$h2_logit <- h2_ordinal_result(fit_h2_ordinal(r, link = "logit"))

# Order contamination: restricted sample, then full sample
res$order <- bind_rows(
  coef_row(fit_order(r, restrict = TRUE), "human:ai_first") |> mutate(sample = "choice last"),
  coef_row(fit_order(r, restrict = FALSE), "human:ai_first") |> mutate(sample = "full"))

for (nm in names(res)) { cat("\n==", nm, "==\n"); print(res[[nm]], n = 30) }
saveRDS(res, sub("_clean\\.rds$", "_secondary.rds", path))
