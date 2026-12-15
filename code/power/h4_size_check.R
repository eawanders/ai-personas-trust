# Size of H4 and of the attribute checks when the planted effects are zero, K = 20.
# Size: how often a test rejects at alpha .05 with no true effect; it should be about 5%.
# Sits beside the pipeline; nothing reads its output. Reads nothing. Writes
# code/_synthetic/power/h4_null_N<N>_nsim<nsim>.csv and prints the rejection rates.
#   Rscript code/power/h4_size_check.R [N] [nsim] [cores]
# Scenario "small" with h4 = 0 (no self-interest x human effect) and priming = 0, but the
# self-interest main effect (attr_main) and the H2/H3 effects still present. A raw-scale
# test could pick up a spurious interaction from the floor: people who see a profession as
# self-interested rate it lower, nearer "Not at all", where gaps compress.
source("code/R/config.R"); source("code/R/simulate.R"); source("code/R/models.R")
library(parallel)
args <- commandArgs(trailingOnly = TRUE)
n <- if (length(args) >= 1) as.integer(args[1]) else 1000L
nsim <- if (length(args) >= 2) as.integer(args[2]) else 500L
cores <- if (length(args) >= 3) as.integer(args[3]) else 2L
dir.create(PATHS$power, recursive = TRUE, showWarnings = FALSE)

# ---- 1. One simulated dataset with no H4 effect: H4, attribute, priming and
# rationalisation tests ----
# TODO(check): ex fits warm, comp, obj and pers, but attr_within() in models.R now makes
# within-person columns only for ATTRIBUTES (si, obj). fit_attribute(r, "warm") fails,
# so tryCatch() below drops every simulation. Not fixed here (comment-only change).
one <- function(i) {
  prm <- set_scenario("small", list(h4 = 0, priming = 0))
  sim <- simulate_long(profession_set(20), n, prm, include_baseline = FALSE, seed = 9e6 + i)
  r <- sim$ratings |> left_join(sim$people |> select(pid, attr_first), by = "pid")
  h4 <- attribute_result(fit_attribute(r, "si", fast = TRUE), "si")
  ex <- bind_rows(lapply(c("warm", "comp", "obj", "pers"), function(a)
    attribute_result(fit_attribute(r, a, fast = TRUE), a)))
  pr <- priming_result(fit_priming(r, fast = TRUE))
  rl <- rationalisation_link(r, "si", fast = TRUE)
  tibble(sim = i, n = n, h4_est = h4$estimate, h4_p = h4$p,
         expl_any_holm = any(p.adjust(ex$p, "holm") < .05),
         priming_main_p = pr$p[1], priming_gap_p = pr$p[2], ratlink_p = rl$p)
}
# ---- 2. Run in parallel, save, and print rejection rates with Monte Carlo SEs ----
t0 <- Sys.time()
res <- bind_rows(mclapply(seq_len(nsim), function(i) tryCatch(one(i), error = function(e) NULL),
                          mc.cores = cores))
cat(sprintf("%d sims in %.1f min\n", nrow(res), as.numeric(difftime(Sys.time(), t0, units = "mins"))))
write_csv(res, file.path(PATHS$power, sprintf("h4_null_N%d_nsim%d.csv", n, nsim)))
pr <- function(x) { p <- mean(x); sprintf("%.3f (MC SE %.3f)", p, sqrt(p * (1 - p) / length(x))) }
print(res |> summarise(sims = n(), h4_reject_2sided = pr(h4_p < .05),
                       h4_reject_predicted = pr(h4_p < .05 & h4_est < 0),
                       h4_mean_est = mean(h4_est),
                       exploratory_any_holm = pr(expl_any_holm),
                       priming_main = pr(priming_main_p < .05), priming_gap = pr(priming_gap_p < .05),
                       rationalisation_link = pr(ratlink_p < .05)) |> t())
