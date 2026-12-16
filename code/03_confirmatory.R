# Step 3 of 5: the confirmatory tests H1-H4 (decisions of 14 Dec 2026). Each test is one
# coefficient from a model in code/R/models.R; the support rule is printed above each
# result.
#   H1  the average human-AI gap is > 0                  fit_h1()
#   H2  the gap grows with the profession's human trust  fit_h2_twostage();
#                                                        h2_linear() is description only
#   H3  the gap shrinks with positive attitudes to AI    fit_moderator(r, "aias_z")
#   H4  the gap shrinks for professions the participant  fit_attribute(r, "si"),
#       sees as more self-interested                     attributes-first half only
# The baseline pair (an ordinary person vs an AI assistant) is not a profession. It is
# left out of every model and reported on its own.
#
# Reads:  <stem>_clean.rds from 02_clean.R.
# Writes: the results to stdout, and <stem>_confirmatory.rds (a list of tables).
#
#   Rscript code/03_confirmatory.R <path to *_clean.rds>
# H2's ordinal model is the slow step (in the simulations: median 9 minutes at
# N = 1,000 and 23 minutes at N = 1,500, nine fits in parallel).
source("code/R/config.R"); source("code/R/models.R")

path <- commandArgs(trailingOnly = TRUE)[1]
d <- readRDS(path)
r <- d$ratings

# ---- 1. Fit the four confirmatory models ----
h1 <- fit_h1(r)
h3 <- fit_moderator(r, "aias_z")
t0 <- Sys.time()
h2 <- fit_h2_twostage(r)
h2_secs <- as.numeric(difftime(Sys.time(), t0, units = "secs"))
h4 <- fit_attribute(r, "si", restrict = TRUE)
# ---- 2. Collect one result row per hypothesis ----
# fit_secs (H2 fit time) and the H4 participant count are for the record only.
res <- list(
  H1 = h1_result(h1),
  H2 = h2 |> mutate(fit_secs = h2_secs),
  H2_descriptive = h2_linear(r),
  H3 = moderator_result(h3, "aias_z"),
  H4 = attribute_result(h4, "si") |>
    mutate(n_participants = length(unique(r$pid[r$attr_first == 1]))),
  baseline = r |> filter(profession == "ordinary") |> group_by(human) |>
    summarise(mean_trust = mean(trust, na.rm = TRUE), .groups = "drop")
)
# ---- 3. Print each result with its pre-registered support rule, then save ----
cat("\nH1: average human-AI gap over the professions (human = 1). Supported if > 0, p < .05\n")
print(res$H1)
cat("\nH2 (primary): two-stage test. Stage 1: ordinal mixed model with one latent gap per\n",
    "   profession. Stage 2: OLS of those gaps on centred profession human trust (t, K - 2 df).\n",
    "   Supported if > 0, p < .05 (gap larger for more trusted professions)\n")
print(res$H2)
cat("\nH2 description only (not a test, no p-value): OLS slope of the profession mean gaps\n",
    "   on the human means, and the slope of AI on human means\n")
print(res$H2_descriptive)
cat("\nH3: human x AIAS-4 (z). Supported if < 0, p < .05\n"); print(res$H3)
cat("\nH4: human x self-interest (within person), attributes-first half. Supported if < 0, p < .05\n")
print(res$H4)
cat("\nBaseline pair (reported separately)\n"); print(res$baseline)
saveRDS(res, sub("_clean\\.rds$", "_confirmatory.rds", path))
