# Step 1 of 5: simulate. Writes a fake Qualtrics export, so that steps 2-5 can be built
# and tested before real data arrive.
#
# Reads:  nothing; all assumptions come from code/R/config.R (scenario, effect sizes).
# Writes: code/_synthetic/<scenario>_K<K>_N<N>_seed<seed>_qualtrics.csv, a CSV in the
#         Qualtrics numeric-export format, with the problem responses that 02_clean.R
#         must remove; and ..._truth.csv, the true gap for each profession.
# Next:   Rscript code/02_clean.R <the _qualtrics.csv file>
#
# Run from the repository root:
#   Rscript code/01_simulate_data.R [scenario] [K professions] [N] [seed]
# e.g. Rscript code/01_simulate_data.R small 20 1000 1
# Defaults: compression, 20, 1000, 1. N is the target number of participants AFTER
# exclusions; the script recruits more, as the real study will.
source("code/R/config.R"); source("code/R/simulate.R")

args <- commandArgs(trailingOnly = TRUE)
scenario <- if (length(args) >= 1) args[1] else "compression"
k <- if (length(args) >= 2) as.integer(args[2]) else 20L
n <- if (length(args) >= 3) as.integer(args[3]) else 1000L
seed <- if (length(args) >= 4) as.integer(args[4]) else 1L

prm <- set_scenario(scenario)
tags <- profession_set(k)
# ---- Recruit enough that about n remain after exclusions ----
# Expected losses: one fifth of the unfinished responses (those that stop before any
# rating), two attention checks, and the two strawberry rules. Duplicates are added on
# top of n_recruit, so they need no allowance.
n_recruit <- ceiling(n / (1 - prm$p_unfinished / 5 - 2 * prm$p_attn_fail -
                          prm$p_strawberry_slow - prm$p_strawberry_wrong))
sim <- simulate_long(tags, n_recruit, prm, seed = seed)
# the proximity question lists the professions in survey order (PROFESSIONS order)
raw <- to_qualtrics(sim, prm, proximity_tags = PROFESSIONS$tag[PROFESSIONS$tag %in% tags])

# ---- Write the export and the true profession gaps ----
stem <- sprintf("%s/%s_K%d_N%d_seed%d", PATHS$synthetic, scenario, k, n, seed)
write_qualtrics_csv(raw, paste0(stem, "_qualtrics.csv"))
write_csv(sim$truth, paste0(stem, "_truth.csv"))
cat(sprintf("Wrote %s_qualtrics.csv (%d rows, %d columns) and the true profession gaps\n",
            stem, nrow(raw), ncol(raw)))
