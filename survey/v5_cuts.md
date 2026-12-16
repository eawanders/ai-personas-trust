# Survey v5: what was cut, and how to bring it back

Decided with Mohsen on 16 Dec 2026, to bring the survey to about 20 minutes for the
100-person test run. Every cut item can return: in the full 1,500-person run if the
test run shows spare time, or in the later main study (the conversation study). The test
run's timing data decide.

- Length: 19.6 minutes at the central speed (14.5 fast, 34.6 slow), from
  `code/power/survey_length.R`. v4 was 25.6 (18.8 to 45.3).
- Pay: £3.00 for about 20 minutes (was £2.25 for about 15 minutes).

## Items cut

Minutes are at the central speed of the length model, for the items only. They match the
figures agreed on 16 Dec after rounding (the model gives CRT 0.88, CMQ 0.33, vaccines and
tax 0.27, proximity 0.53, personalisation 1.43).

| Item cut | Export tags | Minutes saved | What used it | Name to remove from `CUT_V5` |
|---|---|---|---|---|
| Ipsos yes/no item, human sources | `H_ipsos_*`, `t_H_ipsos` | 1.40 | The Ipsos benchmark in `code/04_secondary_exploratory.R` (section 3) | `ipsos` |
| CRT reasoning puzzles | `crt_1`, `crt_2`, `crt_3`, `crt_seen` | 0.88 | Exploratory moderator `crt` | `crt` |
| Conspiracy mentality (CMQ) | `cmq_1` to `cmq_5` | 0.33 | Exploratory moderator `cmq` | `cmq` |
| Vaccines and tax/spend | `vax_safe`, `vax_children`, `tax_spend`, `t_cov_domain` | 0.27 | Exploratory moderators `vax` and `tax_spend` | `vaccines_tax` |
| Proximity question | `proximity`, `t_cov_prox` | 0.53 | `fit_proximity()` in `code/R/models.R`, run in `04` (section 4); the `close` column | `proximity` |
| AI advice items | `ai_advice_health`, `ai_advice_money`, `ai_advice_politics` | 0.20 | No analysis | `ai_advice` |
| Open questions | `open_more`, `open_less`, `t_end` | 1.00 | No analysis | `open_questions` |
| Attribute: need for personalisation | `attr_pers_*`, `t_attr_pers` | 1.43 | Exploratory attribute (Holm family with warmth and competence) | `attr_pers` |
| "Strawberry" LLM check | `strawberry`, `strawberry_t` | 0.25 | An exclusion step in `code/R/clean.R` | Not in `CUT_V5`: deleted (see below) |
| **Total** | | **6.29** | | |

The cuts also remove seven page turns (0.23 minutes) and the page timer of the CMQ and
CRT block (`t_cov_disp`). The pilot question adds 0.50 minutes. Net: 25.6 minus 6.29
minus 0.23 plus 0.50 gives 19.6 minutes.

## Added for the pilot only

`pilot_feedback`: "Was anything in this survey unclear or difficult to answer?
(optional)". One open text box, after every substantive question and before demographics.
No analysis uses it. For the main study, set `PILOT_FEEDBACK = False` in
`survey/build_qsf.py`.

## Kept, unchanged

- Trust ratings, human and AI persona (primary outcome), and the help/harm ratings.
- The choice question (human or AI persona).
- AIAS-4 (H3), `ai_use`, `ai_trust`, `ai_know`.
- `left_right`, `pol_attention`, party and vote, `social_trust`, institutional trust.
- Four attributes: self-interest (H4, confirmatory), warmth, competence, objectivity.
- Both attention checks, consent, demographics, debrief.
- Randomisation and counterbalancing.
- Qualtrics bot detection (reCAPTCHA score), duplicate detection and security fields.

## How to restore a cut item

1. **Survey.** Remove its name from `CUT_V5` at the top of `survey/build_qsf.py` and
   rebuild both files. The code that builds each cut block is still in the builder.
2. **Fake data.** Remove its pattern from `V5_CUT_COLS` in `code/R/config.R`, so
   `code/01_simulate_data.R` writes its columns again. `ai_advice` and the open questions
   were never simulated.
3. **Cleaning.** No change. `code/R/clean.R` builds each variable when its columns are in
   the export.
4. **Analysis.** The Ipsos benchmark, the proximity test and the personalisation attribute
   run again by themselves when their columns are present. For a moderator (`crt`, `cmq`,
   `vax`, `tax_spend`), add its name back to `mods` in
   `code/04_secondary_exploratory.R`.
5. **Length and documents.** `items()` in `code/power/survey_length.R` sets the cut items
   to zero for v5; change it to match. Update the length and pay in the information sheet
   (`survey/materials/` and the ethics copy), the survey description in the builder, and
   the pre-registration draft.

The free preview build (`--free`, 30-question cap) has 23 questions in v5 and exactly 30
with every cut restored and the pilot question on.

## The "strawberry" LLM check

This was a placeholder that never had real wording. v5 deletes it outright: the survey
item and its page timer, `derive_strawberry()` and the exclusion step in
`code/R/clean.R`, and the `p_strawberry_*` simulation parameters. To see the old code,
look at commit `1a275a1`. The exclusions are now, in order: reCAPTCHA, duplicates,
attention, at least one human-AI trust pair.

## Still open

- Attention rule: `"either"` (exclude on failing either check) is the default. To confirm
  against `"both"`; see the TODO at `EXCLUSIONS` in `code/R/clean.R`.
- The models have no control variables. That is unchanged.
