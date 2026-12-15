# Step 5 of 5: figures from the cleaned data. Descriptive only; the tests are in 03 and 04.
# On synthetic data they go to code/_synthetic/figures and carry "SYNTHETIC" in the title,
# so they cannot be mistaken for results.
#
# Reads:  <stem>_clean.rds from 02_clean.R. The path decides the output folder: a path
#         that contains "_synthetic" counts as synthetic data.
# Writes: three PNG files, <stem>_gap_by_profession.png, <stem>_h2_comparison.png and
#         <stem>_h2_gap_by_trust.png, to code/_synthetic/figures/ or output/figures/.
#
#   Rscript code/05_figures.R <path to *_clean.rds>
source("code/R/config.R"); source("code/R/models.R")
suppressPackageStartupMessages(library(ggplot2))

path <- commandArgs(trailingOnly = TRUE)[1]
synthetic <- grepl("_synthetic", path)
out_dir <- if (synthetic) PATHS$figures_synthetic else "output/figures"
dir.create(out_dir, recursive = TRUE, showWarnings = FALSE)
tag <- if (synthetic) "SYNTHETIC DATA: " else ""
stem <- sub("_clean\\.rds$", "", basename(path))
r <- readRDS(path)$ratings
ipsos <- PROFESSIONS |> select(profession = tag, ipsos, human)

# ---- 1. Gap per profession, ordered by Ipsos trust ----
g <- per_profession_tests(r) |> left_join(ipsos, by = "profession") |>
  mutate(label = reorder(human, ifelse(is.na(ipsos), 73, ipsos)))
p1 <- ggplot(g, aes(gap, label)) +
  geom_vline(xintercept = 0, linetype = 2) +
  geom_pointrange(aes(xmin = lo, xmax = hi), shape = 21, fill = "white") +
  labs(x = "Human minus AI-persona trust (1-5 scale), 95% CI", y = NULL,
       title = paste0(tag, "human-AI trust gap by profession"),
       subtitle = "Ordered by Ipsos Veracity Index 2025 (musicians placed at the artists' 73%)") +
  theme_minimal(base_size = 11)
ggsave(file.path(out_dir, paste0(stem, "_gap_by_profession.png")), p1, width = 7, height = 5, dpi = 200)

# ---- 2. H2: AI-persona means against human means, with the line of full transfer ----
m <- profession_means(r) |> left_join(ipsos, by = "profession")
p2 <- ggplot(m, aes(human_mean, ai_mean)) +
  geom_abline(slope = 1, intercept = 0, linetype = 2) +
  geom_smooth(method = "lm", formula = y ~ x, se = FALSE, colour = "black", linewidth = 0.5) +
  geom_point(shape = 21, fill = "grey60", size = 2.5) +
  geom_text(aes(label = sub("^An? ", "", human)), size = 3, vjust = -0.9) +
  labs(x = "Mean trust in the human professional", y = "Mean trust in its AI persona",
       title = paste0(tag, "H2: trust in AI personas against trust in professions"),
       subtitle = "Dashed: full transfer (slope 1). Solid: fitted slope. Below dashed = AI penalty") +
  coord_equal() + theme_minimal(base_size = 11)
ggsave(file.path(out_dir, paste0(stem, "_h2_comparison.png")), p2, width = 6.5, height = 6.5, dpi = 200)

# ---- 3. H2 as decided (14 Dec): the gap against the profession's human trust ----
# Black and grey only, shape for sign, so it reads without colour (red-green colour
# blindness).
p3 <- ggplot(m, aes(human_mean, gap)) +
  geom_hline(yintercept = 0, linetype = 2) +
  geom_smooth(method = "lm", formula = y ~ x, se = FALSE, colour = "black", linewidth = 0.5) +
  geom_point(aes(shape = gap < 0), fill = "grey60", size = 2.5) +
  scale_shape_manual(values = c(`FALSE` = 21, `TRUE` = 24),
                     labels = c("Human trusted more", "AI persona trusted more"), name = NULL) +
  geom_text(aes(label = sub("^An? ", "", human)), size = 3, vjust = -0.9) +
  labs(x = "Mean trust in the human professional (1-5)",
       y = "Human minus AI-persona mean trust",
       title = paste0(tag, "H2: is the gap larger for more trusted professions?"),
       subtitle = "Raw-scale view (floor-sensitive); the test is the ordinal model") +
  theme_minimal(base_size = 11) + theme(legend.position = "bottom")
ggsave(file.path(out_dir, paste0(stem, "_h2_gap_by_trust.png")), p3, width = 7, height = 5.5, dpi = 200)
cat("Wrote figures to", out_dir, "\n")
