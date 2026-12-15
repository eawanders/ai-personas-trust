# Write a synthetic Qualtrics export.
# Run from the repository root:
#   Rscript code/01_simulate_data.R [scenario] [K professions] [N] [seed]
# e.g. Rscript code/01_simulate_data.R small 20 1000 1
source("code/R/config.R"); source("code/R/simulate.R")

args <- commandArgs(trailingOnly = TRUE)
scenario <- if (length(args) >= 1) args[1] else "compression"
k <- if (length(args) >= 2) as.integer(args[2]) else 20L
n <- if (length(args) >= 3) as.integer(args[3]) else 1000L
seed <- if (length(args) >= 4) as.integer(args[4]) else 1L

prm <- set_scenario(scenario)
tags <- profession_set(k)
# recruit enough that about n remain after exclusions, as the real study does
n_recruit <- ceiling(n / (1 - prm$p_unfinished / 5 - 2 * prm$p_attn_fail -
                          prm$p_strawberry_slow - prm$p_strawberry_wrong))
sim <- simulate_long(tags, n_recruit, prm, seed = seed)
raw <- to_qualtrics(sim, prm, proximity_tags = tags)

stem <- sprintf("%s/%s_K%d_N%d_seed%d", PATHS$synthetic, scenario, k, n, seed)
write_qualtrics_csv(raw, paste0(stem, "_qualtrics.csv"))
write_csv(sim$truth, paste0(stem, "_truth.csv"))
cat(sprintf("Wrote %s_qualtrics.csv (%d rows, %d columns) and the true profession gaps\n",
            stem, nrow(raw), ncol(raw)))
