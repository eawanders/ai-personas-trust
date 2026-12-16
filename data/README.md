# Data

Pointers only. No participant data goes into this repository. `.gitignore` blocks every
file in this folder except this README.

## Raw Qualtrics export

- **What it is:** the Qualtrics "numeric values" CSV export of the survey. It has three
  header rows (export tags, question text, import IDs). `code/02_clean.R` reads it as is.
- **Personal data it holds:** `PROLIFIC_PID`, IP address and location fields, and free-text
  answers. It is personal data under UK GDPR.
- **Where it lives:** **TODO:** the approved secure storage location (per the CUREC
  approval). Never in git, never in a cloud folder that the ethics approval does not cover.
- **Ethics reference:** **TODO:** CUREC reference number.

## De-identification plan (TODO checklist)

Do these steps on the raw export before any file leaves secure storage.

- [ ] Run the duplicates exclusion first. `code/R/clean.R` uses `PROLIFIC_PID` to keep the
      first response per person, so the ID must exist when that step runs. Alternatively,
      replace it with a random participant number before cleaning.
- [ ] Drop `PROLIFIC_PID` (and `STUDY_ID`, `SESSION_ID` if the export has them).
- [ ] Drop `IPAddress`, `LocationLatitude`, `LocationLongitude`. (In `ai_personas_v3_live.qsf`,
      "anonymize responses" is off, so Qualtrics records these fields.)
- [ ] Drop `RecipientEmail`, `RecipientFirstName`, `RecipientLastName`,
      `ExternalReference` if present.
- [ ] Drop the free-text answers: `pilot_feedback` (v5 pilot), `open_more`, `open_less`,
      `open_general` (not asked in v5), and every
      "other, please specify" `*_TEXT` column (for example `gender`, `religion`,
      `vote_2024`, `party_id`).
- [ ] Decide whether `StartDate`, `EndDate` and `RecordedDate` stay, or are coarsened.
- [ ] Check the remaining demographics for small cells that could identify a person.
- [ ] Re-run `code/02_clean.R` to `code/05_figures.R` on the de-identified file and check
      that every pre-registered result is unchanged.
- [ ] Deposit the de-identified file and a codebook. **TODO:** name the repository and add
      the DOI here.
