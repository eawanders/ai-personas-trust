# Final power run at K = 20 (decisions of 14 Dec 2026). Power: the share of simulated
# studies in which each pre-registered test finds the assumed effect. Sits beside the
# pipeline; nothing reads its output. Reads nothing. Writes, to code/_synthetic/power/,
# final_K20_<scenario>_nsim<nsim>_ord<nsim_ordinal>_N<Ns>_sims.csv (one row per
# simulation) and ..._summary.csv (power per N), and prints the summary.
#   Rscript code/power/power_grid.R [nsim] [nsim_ordinal] [cores] [Ns, comma-separated] [scenario]
# e.g. OPENBLAS_NUM_THREADS=1 Rscript code/power/power_grid.R 300 100 9 600,1000,1500 small
# Each simulation draws new profession gaps, attributes and a new sample, then fits
#   H1  profession FE x human, (1 + human | pid)          p < .05 and gap > 0
#   H3  H1 model + human x aias_z                          p < .05 and estimate < 0
#   H4  human x self-interest (within person), attr_first = 1 half; p < .05, estimate < 0
#   boost: at least one profession with a significant AI boost (paired t, Holm over 20)
#   H2  ordinal (clmm, probit) on the first nsim_ordinal simulations only (slow);
#       linear secondary on all.
# lme4 fits use a normal approximation for p (df are in the thousands).
# The earlier K x N grid (v3, bootstrap H2) is in power_*_nsim100.csv.
# TODO(check): those files are not in this repository (code/_synthetic/ is gitignored);
# say where they are kept.
source("code/R/config.R"); source("code/R/simulate.R"); source("code/R/models.R")
library(parallel)

args <- commandArgs(trailingOnly = TRUE)
nsim <- if (length(args) >= 1) as.integer(args[1]) else 300L
nsim_ord <- if (length(args) >= 2) as.integer(args[2]) else 100L
cores <- if (length(args) >= 3) as.integer(args[3]) else max(1, detectCores() - 1)
Ns <- if (length(args) >= 4) as.integer(strsplit(args[4], ",")[[1]]) else c(600, 1000, 1500)
scenario <- if (length(args) >= 5) args[5] else "small"
K <- 20L
dir.create(PATHS$power, recursive = TRUE, showWarnings = FALSE)

# ---- 1. One simulated study: fit every test, record estimate and success ----
# aias_z here is the standardised true AI attitude (no AIAS-4 items are simulated).
one_sim <- function(n, i) {
  prm <- set_scenario(scenario)
  sim <- simulate_long(profession_set(K), n, prm, include_baseline = FALSE,
                       seed = 1e6 * match(scenario, names(SCENARIOS)) + 1e4 * K + n + i)
  r <- sim$ratings |>
    left_join(sim$people |> transmute(pid, attr_first, aias_z = as.numeric(scale(ai_att))),
              by = "pid")
  h1 <- h1_result(fit_h1(r, fast = TRUE))
  h3 <- moderator_result(fit_moderator(r, "aias_z", fast = TRUE), "aias_z")
  h4 <- attribute_result(fit_attribute(r, "si", fast = TRUE), "si")
  lin <- h2_linear(r, with_p = TRUE)[1, ]
  pp <- per_profession_tests(r)
  ord <- tibble(estimate = NA_real_, p = NA_real_, secs = NA_real_)
  if (i <= nsim_ord) {
    t0 <- Sys.time()
    o <- tryCatch(h2_ordinal_result(fit_h2_ordinal(r)), error = function(e) NULL)
    if (!is.null(o)) ord <- tibble(estimate = o$estimate, p = o$p,
                                   secs = as.numeric(difftime(Sys.time(), t0, units = "secs")))
  }
  n_true_boost <- sum(sim$truth$gap < 0)
  tibble(k = K, n = n, scenario = scenario, sim = i,
         h1_est = h1$estimate, h1_sig = h1$p < .05 & h1$estimate > 0,
         h3_est = h3$estimate, h3_sig = h3$p < .05 & h3$estimate < 0,
         h4_est = h4$estimate, h4_sig = h4$p < .05 & h4$estimate < 0,
         h2_ord_est = ord$estimate, h2_ord_sig = ord$p < .05 & ord$estimate > 0,
         h2_ord_secs = ord$secs,
         h2_lin_est = lin$estimate, h2_lin_sig = lin$p < .05 & lin$estimate > 0,
         n_sig_boost = sum(pp$p_holm < .05 & pp$gap < 0), n_true_boost = n_true_boost)
}

# ---- 2. Run all N x simulation jobs in parallel ----
# ordinal jobs first, so the slow fits spread across the cores
jobs <- expand_grid(n = Ns, i = seq_len(nsim)) |> arrange(i > nsim_ord, desc(n))
t0 <- Sys.time()
res <- bind_rows(mclapply(seq_len(nrow(jobs)), function(j)
  tryCatch(one_sim(jobs$n[j], jobs$i[j]), error = function(e) NULL),
  mc.cores = cores, mc.preschedule = FALSE))
cat(sprintf("%d of %d simulations ran in %.1f min\n", nrow(res), nrow(jobs),
            as.numeric(difftime(Sys.time(), t0, units = "mins"))))
stem <- sprintf("final_K20_%s_nsim%d_ord%d_N%s", scenario, nsim, nsim_ord, paste(Ns, collapse = "-"))
write_csv(res, file.path(PATHS$power, paste0(stem, "_sims.csv")))

# ---- 3. Power per N: share of successes (Monte Carlo SE) [number of simulations] ----
pw <- function(x) { x <- x[!is.na(x)]; p <- mean(x)
  sprintf("%.2f (%.2f) [%d]", p, sqrt(p * (1 - p) / length(x)), length(x)) }
summary <- res |> group_by(scenario, k, n) |>
  summarise(H1 = pw(h1_sig), H2_ordinal = pw(h2_ord_sig), H2_linear = pw(h2_lin_sig),
            H3 = pw(h3_sig), H4 = pw(h4_sig), boost_found = pw(n_sig_boost > 0),
            true_boost_profs = mean(n_true_boost),
            ord_secs_median = median(h2_ord_secs, na.rm = TRUE), .groups = "drop")
cat("Cells: power (Monte Carlo SE) [simulations]\n")
write_csv(summary, file.path(PATHS$power, paste0(stem, "_summary.csv")))
print(as.data.frame(summary))
