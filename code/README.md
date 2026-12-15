# Analysis code (R)

Everything runs from the repository root. Synthetic data, results and
figures go to `code/_synthetic/`, which git ignores.

## Pipeline

v4 design (decisions of 14 Dec 2026): K = 20 professions, five attribute ratings per
profession (self-interest and objectivity), H1-H4. The simulation results are in the
design memo `v4_simulation_results.md`, which is kept with the paper, not in this
repository. The top-level `README.md` shows how the steps fit and where each hypothesis
is tested.

| Step | Script | Does |
|---|---|---|
| 1 | `01_simulate_data.R [scenario] [K] [N] [seed]` | Writes a fake Qualtrics export (export tags, three header rows): trust, Ipsos (human sources only), help/harm, choice, 100 attribute ratings (5 attributes x 20 professions), `attr_first`, strawberry check, reCAPTCHA status, duplicates, unfinished and inattentive responses |
| 2 | `02_clean.R <qualtrics.csv>` | Applies the v4 exclusions in order (reCAPTCHA, duplicates, attention, strawberry, >= 1 human-AI pair), logs each step, writes `*_clean.rds` |
| 3 | `03_confirmatory.R <clean.rds>` | H1 (profession fixed effects), H2 (ordinal mixed model; linear secondary), H3 (signed), H4 (self-interest, attributes-first half) |
| 4 | `04_secondary_exploratory.R <clean.rds>` | H1 robustness (crossed RE, CR2, no exclusions), help/harm and choice, Ipsos benchmark, per-profession tests, fact vs taste (objectivity attribute), moderators, proximity, warmth, competence and need for personalisation (exploratory, Holm over the three), priming and rationalisation checks, dropout by order, H2 with a logit link, order check |
| 5 | `05_figures.R <clean.rds>` | Gap by profession; human vs AI means; gap against human trust. Grey and black, shape for categories |
| – | `power/h2_size_check.R [scenarios] [N] [nsim] [cores] [link]` | Size and power of the ordinal and linear H2 tests |
| – | `power/h4_size_check.R [N] [nsim] [cores]` | Size of H4 and of the attribute checks with no planted effect |
| – | `power/power_grid.R [nsim] [nsim_ordinal] [cores] [Ns] [scenario]` | Final power run at K = 20 |
| – | `power/survey_length.R` | Item counts and minutes per participant, v3 vs v4, and candidate cuts (still counts five attributes; see its header) |

Example (H2's ordinal model takes about 2-3 minutes at N = 1,000):

```sh
Rscript code/01_simulate_data.R small 20 1000 1
Rscript code/02_clean.R code/_synthetic/small_K20_N1000_seed1_qualtrics.csv
Rscript code/03_confirmatory.R code/_synthetic/small_K20_N1000_seed1_clean.rds
```

Set `OPENBLAS_NUM_THREADS=1` for the power scripts, which fork one R process per core.

On real data, steps 2-5 run unchanged on the Qualtrics numeric CSV export.

## Files in `R/`

- `config.R`: the 28 Ipsos groups plus musicians, profession sets for each K, scales, and
  every simulation assumption (scenarios `null`, `constant`, `compression`, `flip`, `small`;
  attribute and H4 parameters).
- `simulate.R`: latent-normal data generator and the Qualtrics-format writer.
- `clean.R`: exclusions (`EXCLUSIONS`, one switch per rule) and long format.
- `models.R`: the models, shared by the analysis scripts and the power grid.

## Packages

R 4.6; `lme4`, `lmerTest`, `ordinal` (H2), `dplyr`, `tidyr`, `readr`, `ggplot2`, `clubSandwich`.
On macOS `nloptr` (needed by `lme4`) builds only after `brew install nlopt cmake`.

## Known limits

- The fake effects are assumptions (`config.R`). They test the code and show precision,
  not what the real effects are.
- Qualtrics recode values are assumed to run 1..n in display order. Check them against a
  "generate test responses" export of the final survey before launch.
- `build_qsf.py` does not set Qualtrics fraud detection. After importing the `.qsf`, turn
  on in Survey options > Security: Bot detection, Duplicate Detection (Post-Survey, flag
  response) and Include Security Fields. Without them the export has no
  `Q_RecaptchaScore`, `Q_RecaptchaStatus` or `Q_DuplicateRespondent`, and `02_clean.R`
  stops at the reCAPTCHA step. (Found in the test export of 15 Dec 2026.)
- Qualtrics generated test responses fill text boxes with placeholder Latin, so all of
  them fail the strawberry check; switch that rule off to test the rest of the pipeline.
- The trust scale is 5-point, as in `survey/build_qsf.py`. The AsPredicted draft says 1-7
  (decision of 14 Dec: keep 5 points, fix the draft).
- `build_qsf.py` now exports the attribute items as `attr_<code>_<profession>`
  (si, warm, comp, obj, pers), and sets `attr_first`, which `clean.R` reads. The strawberry
  (LLM check) item is a placeholder. The survey exports the answer `strawberry` and the
  timer column `strawberry_t_Page Submit`; `clean.R` (`derive_strawberry()`) scores the
  answer against `STRAWBERRY_ANSWER`, which must be set once Cameron / Tom send the item.
