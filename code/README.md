# Analysis code (R)

Everything runs from the repository root. Synthetic data, results and
figures go to `code/_synthetic/`, which git ignores.

## Pipeline

v4 design (decisions of 14 Dec 2026): K = 20 professions, attribute ratings per
profession, H1-H4. v5 (16 Dec 2026) cut items from the survey to bring it to about 20
minutes for the pilot: four attributes in place of five, and no Ipsos item, CRT, CMQ,
vaccines and tax items, proximity question, AI advice items or LLM check
(`survey/v5_cuts.md`). Cleaning and analysis build each variable only if its columns are
in the export, so a cut item that returns is picked up. The simulation results are in the
design memo `v4_simulation_results.md`, which is kept with the paper, not in this
repository. The top-level `README.md` shows how the steps fit and where each hypothesis
is tested.

| Step | Script | Does |
|---|---|---|
| 1 | `01_simulate_data.R [scenario] [K] [N] [seed]` | Writes a fake Qualtrics export (export tags, three header rows): trust, help/harm, choice, 80 attribute ratings (4 attributes x 20 professions), `attr_first`, reCAPTCHA status, duplicates, unfinished and inattentive responses. `V5_CUT_COLS` in `R/config.R` lists the cut items it leaves out |
| 2 | `02_clean.R <qualtrics.csv>` | Applies the exclusions in order (reCAPTCHA, duplicates, attention, >= 1 human-AI pair), logs each step, writes `*_clean.rds` |
| 3 | `03_confirmatory.R <clean.rds>` | H1 (profession fixed effects), H2 (two-stage ordinal test; linear slope as description only), H3 (signed), H4 (self-interest, attributes-first half) |
| 4 | `04_secondary_exploratory.R <clean.rds>` | H1 robustness (crossed RE, CR2, no exclusions), help/harm and choice, per-profession tests, fact vs taste (objectivity attribute), seven moderators, warmth and competence (exploratory, Holm over the two), priming and rationalisation checks, dropout by order, H2 with a logit link, order check. The Ipsos benchmark and the proximity test run only if their items return |
| 5 | `05_figures.R <clean.rds>` | Gap by profession; human vs AI means; gap against human trust. Grey and black, shape for categories |
| – | `power/h2_size_check.R [scenarios] [N] [nsim] [cores] [link] [seed offset] [method]` | Size and power of the two-stage and one-model ordinal H2 tests and the linear slope |
| – | `power/h4_size_check.R [N] [nsim] [cores]` | Size of H4 and of the attribute checks with no planted effect |
| – | `power/power_grid.R [nsim] [nsim_ordinal] [cores] [Ns] [scenario]` | Final power run at K = 20 |
| – | `power/survey_length.R` | Item counts and minutes per participant for v3, v4 and v5, and the minutes each cut saves |

Example (H2's ordinal model is slow: about 10 minutes at N = 1,000):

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
- `build_qsf.py` sets Qualtrics fraud detection in the survey options (bot detection,
  duplicate detection, security fields). After an import, check Survey options > Security
  shows all three on; without them `02_clean.R` stops at the reCAPTCHA step.
- The trust scale is 5-point, as in `survey/build_qsf.py`. The AsPredicted draft says 1-7
  (decision of 14 Dec: keep 5 points, fix the draft).
- `build_qsf.py` now exports the attribute items as `attr_<code>_<profession>`
  (si, warm, comp, obj; pers is cut in v5), and sets `attr_first`, which `clean.R` reads.
- The attention rule is `"either"` (exclude on failing either check). TODO (16 Dec 2026):
  confirm 'either' vs 'both'; see `EXCLUSIONS` in `R/clean.R`.
- `simulate_long()` still draws the Ipsos item and the fifth attribute, so the seeds of
  the recorded size and power runs give the same data; the fake export leaves them out.
