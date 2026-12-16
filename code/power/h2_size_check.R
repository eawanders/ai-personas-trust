# Size and power of the H2 tests: two-stage (primary, method "twostage"), the earlier
# one-model ordinal test (method "ordinal") and the linear description, K = 20.
# Size: how often a test rejects when there is no H2 effect (scenarios null and
# constant); it should be about 5% at alpha .05. Power: how often it rejects when there
# is one (e.g. compression, small). Sits beside the pipeline; nothing reads its output.
# Reads nothing. Simulates with simulate_long() and fits fit_h2_twostage() or
# fit_h2_ordinal(), and h2_linear(), from code/R/models.R, so with method "twostage" it
# tests the exact code 03_confirmatory.R runs.
#
#   Rscript code/power/h2_size_check.R [scenarios] [N] [nsim] [cores] [link] [seed offset]
#                                      [method]
# e.g. Rscript code/power/h2_size_check.R null,constant 1000 200 9 probit 0 twostage
# Writes one row per simulation to code/_synthetic/power/h2_check_<...>.csv, with the
# clmm fit time. Run with OPENBLAS_NUM_THREADS=1 so the forked fits do not compete.
source("code/R/config.R"); source("code/R/simulate.R"); source("code/R/models.R")
library(parallel)

args <- commandArgs(trailingOnly = TRUE)
scenarios <- if (length(args) >= 1) strsplit(args[1], ",")[[1]] else c("null", "constant")
n <- if (length(args) >= 2) as.integer(args[2]) else 1000L
nsim <- if (length(args) >= 3) as.integer(args[3]) else 200L
cores <- if (length(args) >= 4) as.integer(args[4]) else max(1, detectCores() - 1)
link <- if (length(args) >= 5) args[5] else "probit"
# 6th arg: seed offset. 0 reproduces the first run; use a new value for fresh samples.
seed_offset <- if (length(args) >= 6) as.integer(args[6]) else 0L
# 7th arg: "ordinal" (one clmm, default) or "twostage" (fit_h2_twostage)
method <- if (length(args) >= 7) args[7] else "ordinal"
K <- 20L
dir.create(PATHS$power, recursive = TRUE, showWarnings = FALSE)

# ---- 1. One simulated dataset: fit both H2 tests, keep the estimates ----
one <- function(scenario, i) {
  prm <- set_scenario(scenario)
  sim <- simulate_long(profession_set(K), n, prm, include_baseline = FALSE,
                       seed = 7e6 + 1e5 * match(scenario, names(SCENARIOS)) + i + seed_offset)
  r <- sim$ratings
  t0 <- Sys.time()
  ord <- tryCatch(
    if (method == "twostage") fit_h2_twostage(r, link = link)
    else h2_ordinal_result(fit_h2_ordinal(r, link = link)),
    error = function(e) tibble(estimate = NA, se = NA, p = NA, converged = FALSE))
  secs <- as.numeric(difftime(Sys.time(), t0, units = "secs"))
  lin <- h2_linear(r, with_p = TRUE)[1, ]
  tibble(scenario = scenario, k = K, n = n, link = link, sim = i,
         true_g1 = prm$g1,
         ord_est = ord$estimate, ord_se = ord$se, ord_p = ord$p, ord_conv = ord$converged,
         ord_secs = secs,
         lin_est = lin$estimate, lin_se = lin$se, lin_p = lin$p)
}

# ---- 2. Run every scenario x simulation in parallel, write one row per simulation ----
jobs <- expand_grid(scenario = scenarios, i = seq_len(nsim))
t0 <- Sys.time()
# each finished simulation is also written to its own file, so progress is visible and a
# stopped run loses nothing
parts <- file.path(PATHS$power, sprintf("h2_parts_%s_N%d_seed%d_%s",
                                        paste(scenarios, collapse = "-"), n, seed_offset, method))
dir.create(parts, recursive = TRUE, showWarnings = FALSE)
res <- bind_rows(mclapply(seq_len(nrow(jobs)), function(j)
  tryCatch({
    r <- one(jobs$scenario[j], jobs$i[j])
    write_csv(r, file.path(parts, sprintf("%s_%04d.csv", jobs$scenario[j], jobs$i[j])))
    r
  }, error = function(e) NULL),
  mc.cores = cores, mc.preschedule = FALSE))
cat(sprintf("%d of %d simulations in %.1f min\n", nrow(res), nrow(jobs),
            as.numeric(difftime(Sys.time(), t0, units = "mins"))))
out <- file.path(PATHS$power, sprintf("h2_check_%s_N%d_%s_nsim%d_seed%d_%s.csv",
                                      paste(scenarios, collapse = "-"), n, link, nsim,
                                      seed_offset, method))
write_csv(res, out)

# ---- 3. Rejection rates per scenario, with 95% Wilson intervals ----
# ord_t18_reject_2sided applies the proposed t (K - 2 df) p-value to the same fits.
wilson <- function(x, m) {   # 95% Wilson interval for a proportion
  p <- x / m; z <- 1.96
  c <- (p + z^2 / (2 * m)) / (1 + z^2 / m)
  h <- z * sqrt(p * (1 - p) / m + z^2 / (4 * m^2)) / (1 + z^2 / m)
  sprintf("%.3f [%.3f, %.3f]", p, c - h, c + h)
}
summ <- res |> filter(!is.na(ord_p)) |> group_by(scenario) |>
  summarise(sims = n(), converged = mean(ord_conv),
            ord_reject_2sided = wilson(sum(ord_p < .05), n()),
            ord_reject_predicted = wilson(sum(ord_p < .05 & ord_est > 0), n()),
            ord_t18_reject_2sided = wilson(sum(2 * pt(-abs(ord_est / ord_se), k - 2) < .05), n()),
            ord_mean_est = mean(ord_est), ord_sd_est = sd(ord_est), ord_mean_se = mean(ord_se),
            lin_reject_2sided = wilson(sum(lin_p < .05), n()),
            lin_reject_predicted = wilson(sum(lin_p < .05 & lin_est > 0), n()),
            lin_mean_est = mean(lin_est),
            secs_median = median(ord_secs), secs_max = max(ord_secs), .groups = "drop")
print(as.data.frame(summ))
write_csv(summ, sub("\\.csv$", "_summary.csv", out))
