# Confirmatory analyses H1-H4 (decisions of 14 Dec 2026).
#   Rscript code/03_confirmatory.R <path to *_clean.rds>
source("code/R/config.R"); source("code/R/models.R")

path <- commandArgs(trailingOnly = TRUE)[1]
d <- readRDS(path)
r <- d$ratings

h1 <- fit_h1(r)
h3 <- fit_moderator(r, "aias_z")
t0 <- Sys.time()
h2 <- fit_h2_ordinal(r)
h2_secs <- as.numeric(difftime(Sys.time(), t0, units = "secs"))
h4 <- fit_attribute(r, "si", restrict = TRUE)
res <- list(
  H1 = h1_result(h1),
  H2 = h2_ordinal_result(h2) |> mutate(fit_secs = h2_secs),
  H2_secondary = h2_linear(r),
  H3 = moderator_result(h3, "aias_z"),
  H4 = attribute_result(h4, "si") |>
    mutate(n_participants = length(unique(r$pid[r$attr_first == 1]))),
  baseline = r |> filter(profession == "ordinary") |> group_by(human) |>
    summarise(mean_trust = mean(trust, na.rm = TRUE), .groups = "drop")
)
cat("\nH1: average human-AI gap over the professions (human = 1). Supported if > 0, p < .05\n")
print(res$H1)
cat("\nH2 (primary): ordinal mixed model, human x centred profession human trust.\n",
    "   Supported if > 0, p < .05 (gap larger for more trusted professions)\n",
    "   WARNING: the z p-value failed the simulated size check (7.5% at alpha .05);\n",
    "   p_t_Km2 (t with K - 2 df) is the proposed fix, pending confirmation\n")
print(res$H2)
cat("\nH2 (secondary, floor-sensitive): profession gaps on human means; slope of AI on human\n",
    "   means is descriptive only\n")
print(res$H2_secondary)
cat("\nH3: human x AIAS-4 (z). Supported if < 0, p < .05\n"); print(res$H3)
cat("\nH4: human x self-interest (within person), attributes-first half. Supported if < 0, p < .05\n")
print(res$H4)
cat("\nBaseline pair (reported separately)\n"); print(res$baseline)
saveRDS(res, sub("_clean\\.rds$", "_confirmatory.rds", path))
