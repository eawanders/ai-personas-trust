# Trust in professions and their AI personas

Analysis code and survey materials for a pre-registered survey experiment.

UK adults on Prolific rate how much they trust 20 professions to tell the truth. They rate
each profession twice: as a human ("a nurse") and as "an AI persona of a nurse". The design
is within-subjects. The survey runs on Qualtrics.

Authors: Edward Anders (Oxford Internet Institute), Cameron Martel (Johns Hopkins Carey
Business School), Mohsen Mosleh (Oxford Internet Institute).

## How the pieces fit

**The study.** Each participant rates 20 professions (nurse, judge, banker...) twice on a
1-5 trust scale: once as the human professional, once as "an AI persona of" that
profession. The human-AI gap is human trust minus AI-persona trust. Four pre-registered
hypotheses ask how big the gap is and what it depends on. Participants also rate each
profession on four attributes (self-interest, warmth, competence, objectivity), either
before or after the trust ratings (random, 50/50).

**The survey is v5** (16 Dec 2026): a shorter version, about 20 minutes, for a
100-person pilot. `survey/v5_cuts.md` lists the items that were cut, the minutes each
saves and how to bring each one back for the main study.

**The pipeline.** Until real data arrive, step 1 makes fake data in the real Qualtrics
format, so steps 2-5 run unchanged on the real export later.

1. **Simulate** (`code/01_simulate_data.R`, uses `code/R/simulate.R`). In: a scenario
   name, K, N and a seed. Out: `code/_synthetic/<stem>_qualtrics.csv`, a fake Qualtrics
   export, and `<stem>_truth.csv`, the true profession gaps.
2. **Clean** (`code/02_clean.R`, uses `code/R/clean.R`). In: a Qualtrics CSV. It applies
   the exclusions in pre-registered order and logs each step, then reshapes to one row
   per participant x profession x side (human or AI persona). Out: `<stem>_clean.rds`.
3. **Confirmatory tests** (`code/03_confirmatory.R`, uses `code/R/models.R`). In:
   `<stem>_clean.rds`. Out: H1-H4 printed, and `<stem>_confirmatory.rds`.
4. **Secondary and exploratory analyses** (`code/04_secondary_exploratory.R`). In:
   `<stem>_clean.rds`. Out: robustness checks and exploratory tests printed, and
   `<stem>_secondary.rds`.
5. **Figures** (`code/05_figures.R`). In: `<stem>_clean.rds`. Out: three PNG files.

Beside the pipeline:

- **Power and size** (`code/power/`) simulate many datasets with `simulate_long()` and fit
  the same model functions from `code/R/models.R`.
- **The survey** (`survey/build_qsf.py`) writes the Qualtrics survey file (`.qsf`). Its
  export tags are the column names that `code/R/clean.R` reads.

**Where each hypothesis is tested.** All model functions are in `code/R/models.R`;
`code/03_confirmatory.R` calls them.

| Hypothesis | Claim | Function | Model |
|---|---|---|---|
| H1 | AI personas are trusted less on average (gap > 0) | `fit_h1()`, `h1_result()` | linear mixed model |
| H2 | The gap is larger for more trusted professions | `fit_h2_twostage()` | two-stage: ordinal (probit) mixed model with one latent gap per profession, then OLS of the gaps on human trust; `h2_linear()` is description only |
| H3 | The gap shrinks as attitudes to AI (AIAS-4) become more positive | `fit_moderator(r, "aias_z")`, `moderator_result()` | H1 model + human x AIAS-4 |
| H4 | The gap is smaller for professions a participant sees as more self-interested | `fit_attribute(r, "si")`, `attribute_result()` | H1 model + human x self-interest, attributes-first half only |

Numbers such as "#16" or "Cameron 14" in the code comments refer to the design decisions
of 14 Dec 2026, taken point by point on Cameron Martel's numbered review comments. That
list is not in this repository. TODO(check): add it, or a link to it.

## Status

- Pre-registration: not yet submitted. **TODO: add the AsPredicted link and number.**
- Data collection: not started. The code runs on synthetic data only.

## Repository layout

```
code/             R analysis pipeline (simulate, clean, confirmatory, secondary, figures)
code/R/           shared settings, simulator, exclusions, models
code/power/       power and size simulations
code/renv.lock    exact R package versions
survey/           Qualtrics survey builder (Python) and the .qsf survey files
data/             pointers only; no participant data is in this repository
preregistration/  the AsPredicted pre-registration (PDF, when submitted)
```

## How to reproduce

Run every command from the repository root. Each script reads its paths relative to
the root. Synthetic data, results and figures go to `code/_synthetic/`, which git ignores.

### 1. Install the R packages

You need R 4.6. The lockfile records R 4.6.2.

```sh
Rscript -e 'install.packages("renv"); renv::restore(lockfile = "code/renv.lock")'
```

The pipeline uses `dplyr`, `tidyr`, `readr`, `ggplot2`, `lme4`, `lmerTest`, `ordinal`
and `clubSandwich`, plus base `parallel`. On macOS, `nloptr` (needed by `lme4`) builds only
after `brew install nlopt cmake`.

### 2. Run the pipeline on synthetic data

```sh
# 1. Write a fake Qualtrics export: [scenario] [K professions] [N] [seed]
Rscript code/01_simulate_data.R small 20 1000 1
# 2. Exclusions and long format
Rscript code/02_clean.R code/_synthetic/small_K20_N1000_seed1_qualtrics.csv
# 3. Confirmatory tests H1-H4 (the H2 ordinal model is slow: about 10 minutes at N = 1,000)
Rscript code/03_confirmatory.R code/_synthetic/small_K20_N1000_seed1_clean.rds
# 4. Secondary and exploratory analyses
Rscript code/04_secondary_exploratory.R code/_synthetic/small_K20_N1000_seed1_clean.rds
# 5. Figures (to code/_synthetic/figures/ for synthetic input, output/figures/ for real data)
Rscript code/05_figures.R code/_synthetic/small_K20_N1000_seed1_clean.rds
```

Scenarios are `null`, `constant`, `compression`, `flip` and `small` (see `code/R/config.R`).
The simulated effects are assumptions. They test the code; they do not predict the results.

On real data, steps 2-5 run unchanged on the Qualtrics numeric CSV export.

### 3. Run the power simulations

The power scripts fork one R process per core. Set `OPENBLAS_NUM_THREADS=1` so the forks do
not compete.

```sh
# Final power run at K = 20: [nsim] [nsim_ordinal] [cores] [Ns, comma-separated] [scenario]
OPENBLAS_NUM_THREADS=1 Rscript code/power/power_grid.R 300 100 9 600,1000,1500 small
# Size and power of the H2 tests: [scenarios] [N] [nsim] [cores] [link] [seed offset] [method]
OPENBLAS_NUM_THREADS=1 Rscript code/power/h2_size_check.R null,constant 1000 200 9 probit 0 twostage
# Size of H4 with no planted effect: [N] [nsim] [cores]
OPENBLAS_NUM_THREADS=1 Rscript code/power/h4_size_check.R 1000 500 2
# Item counts and minutes per participant
Rscript code/power/survey_length.R
```

Results go to `code/_synthetic/power/` and `code/_synthetic/length/`.

### 4. Rebuild the Qualtrics survey file

`survey/build_qsf.py` writes the `.qsf` file next to itself. It needs Python 3 and the
standard library only.

```sh
python3 survey/build_qsf.py          # writes survey/ai_personas_trust_pilot.qsf
python3 survey/build_qsf.py --free   # preview that fits a free Qualtrics account
```

`CUT_V5` at the top of the builder names the items left out of v5; remove a name to
restore that item. `PILOT_FEEDBACK` switches the pilot-only feedback question on or off.

Import the file in Qualtrics: Create project > Survey > From a file.

Qualtrics rejects a file without a real owner ID. Set yours before you build:
`export QUALTRICS_OWNER_ID=UR_...`. The committed `.qsf` files hold the placeholder
`UR_OWNERIDNOTSET`, so rebuild them before you import.

The builder reads the participant information sheet and the debrief from
`survey/materials/`, copies of the documents in the ethics application.

`survey/qsf_to_html.py <survey.qsf> <output.html>` renders a `.qsf` file as a readable
HTML document.

## Data

This repository holds no participant data. Raw Qualtrics exports contain Prolific IDs and
free text, and they never go into git. A de-identified dataset will be deposited at
publication. **TODO: name the repository and add its DOI.** See `data/README.md`.

## Licence

- Code (`code/`, `survey/*.py`): MIT. See `LICENSE`.
- Survey materials (survey wording and the `.qsf` files): CC BY 4.0. See
  `LICENSE-materials.md`.

## How to cite

See `CITATION.cff`. GitHub shows a "Cite this repository" button from that file.
**TODO: add the DOI when the archive exists.**
