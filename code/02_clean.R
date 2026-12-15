# Clean a Qualtrics export: exclusions (logged step by step) and long format.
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
