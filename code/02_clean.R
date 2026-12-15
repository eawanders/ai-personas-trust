# Step 2 of 5: clean. Applies the pre-registered exclusions, in order, and reshapes the
# data for the models. The rules and their order are in code/R/clean.R (EXCLUSIONS).
#
# Reads:  a Qualtrics numeric CSV export (three header rows), real or from step 1.
# Writes: <stem>_clean.rds next to the input, a list with
#           ratings: one row per participant x profession x side (human 1, AI persona 0)
#           choices: one row per participant x profession (chose the human or not)
#           people:  one row per participant (order conditions and covariates)
#           exclusion_log: participants left after each exclusion step (also printed)
# Next:   03_confirmatory.R, 04_secondary_exploratory.R and 05_figures.R read the .rds.
#
#   Rscript code/02_clean.R <path to Qualtrics CSV>
source("code/R/config.R"); source("code/R/clean.R")

path <- commandArgs(trailingOnly = TRUE)[1]
stopifnot(!is.na(path), file.exists(path))
out <- clean_qualtrics(path)
print(out$exclusion_log)
stem <- sub("_qualtrics\\.csv$", "", path)
saveRDS(out, paste0(stem, "_clean.rds"))
cat(sprintf("Analysed: %d participants, %d ratings -> %s_clean.rds\n",
            nrow(out$people), nrow(out$ratings), stem))
