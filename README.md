# Trust in professions and their AI personas

Analysis code and survey materials for a pre-registered survey experiment.

UK adults on Prolific rate how much they trust 20 professions to tell the truth. They rate
each profession twice: as a human ("a nurse") and as "an AI persona of a nurse". The design
is within-subjects. The survey runs on Qualtrics.

Authors: Edward Anders (Oxford Internet Institute), Cameron Martel (Johns Hopkins Carey
Business School), Mohsen Mosleh (Oxford Internet Institute).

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
# 3. Confirmatory tests H1-H4 (the H2 ordinal model takes 2-3 minutes at N = 1,000)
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
# Size and power of the H2 tests: [scenarios] [N] [nsim] [cores] [link]
OPENBLAS_NUM_THREADS=1 Rscript code/power/h2_size_check.R null,constant 1000 200 9 probit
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
