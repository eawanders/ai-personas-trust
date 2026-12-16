# Shared settings: the professions, the response scales, the simulation assumptions and
# the output paths. Every script sources this file first; it reads and writes nothing.
#
# Used by: every script in code/ and code/power/. The analysis (02-05) needs only
# PROFESSIONS, TRUST_LEVELS and PATHS; everything under "Simulation parameters" feeds the
# fake data (01 and the power scripts) and has no effect on real data.

suppressPackageStartupMessages({
  library(dplyr)
  library(tidyr)
  library(readr)
})

# Paths are relative to the repository root. Run scripts from there.
PATHS <- list(
  synthetic = "code/_synthetic",            # fake data and results; gitignored
  figures_synthetic = "code/_synthetic/figures",
  power = "code/_synthetic/power"
)

# ---- 1. Professions ------------------------------------------------------------
# All 28 groups in the Ipsos Veracity Index 2025 (% of 1,022 GB adults 16+ who would
# generally trust them to tell the truth; telephone, 5-11 Nov 2025; Ipsos charts PDF p. 2),
# plus musicians, which Ipsos does not ask about.
# in_v3: in the v3 survey (12 professions plus the baseline pair). type: the RQ1 label
# from design v3. type is kept for reference only; fact vs taste now uses the
# objectivity attribute.
# The "ordinary" row is the generic baseline pair, not a profession.
PROFESSIONS <- tribble(
  ~tag,             ~human,                                     ~ipsos, ~type,      ~in_v3,
  "nurse",          "A nurse",                                  92,     "fact",     TRUE,
  "engineer",       "An engineer",                              90,     "fact",     FALSE,
  "doctor",         "A doctor",                                 85,     "fact",     TRUE,
  "teacher",        "A teacher",                                82,     "fact",     TRUE,
  "professor",      "A professor",                              82,     "fact",     FALSE,
  "scientist",      "A scientist",                              81,     "fact",     TRUE,
  "curator",        "A museum curator",                         79,     NA,         FALSE,
  "historian",      "A historian",                              79,     NA,         FALSE,
  "judge",          "A judge",                                  78,     NA,         FALSE,
  "artist",         "An artist",                                73,     "taste",    TRUE,
  "ordinary",       "The ordinary man or woman in the street",  61,     "baseline", TRUE,
  "priest",         "A priest",                                 55,     "values",   TRUE,
  "civilservant",   "A civil servant",                          52,     "fact",     TRUE,
  "police",         "A police officer",                         51,     NA,         FALSE,
  "banker",         "A banker",                                 46,     "fact",     TRUE,
  "pollster",       "A pollster",                               45,     NA,         FALSE,
  "newsreader",     "A TV news reader",                         45,     NA,         FALSE,
  "unionofficial",  "A trade union official",                   45,     NA,         FALSE,
  "charityceo",     "A charity chief executive",                45,     NA,         FALSE,
  "landlord",       "A private residential landlord",           34,     NA,         FALSE,
  "estateagent",    "An estate agent",                          32,     NA,         FALSE,
  "businessleader", "A business leader",                        31,     NA,         FALSE,
  "councillor",     "A local councillor",                       30,     NA,         FALSE,
  "journalist",     "A journalist",                             26,     "fact",     TRUE,
  "adexec",         "An advertising executive",                 16,     NA,         FALSE,
  "minister",       "A government minister",                    14,     NA,         FALSE,
  "politician",     "A politician",                             9,      "other",    TRUE,
  "influencer",     "A social media influencer",                6,      "other",    TRUE,
  "musician",       "A musician",                               NA,     "taste",    TRUE
)

# Musicians have no Ipsos figure. The simulation assumes the artists' figure (73).
# This is an assumption for fake data only.
ASSUMED_IPSOS <- c(musician = 73)

# The v3 set: 12 professions plus the baseline pair.
V3_TAGS <- PROFESSIONS$tag[PROFESSIONS$in_v3]

# profession_set(k): the k professions to simulate (the baseline pair is not included).
# Each set keeps the v3 set and adds Ipsos groups. The added groups fill the low-trust
# band first, where an AI boost ("flip") would appear, then the middle and the top.
# profession_set(20) gives the same 20 professions as the v4 survey (build_qsf.py
# SOURCES), so K = 20 is the decided set; the other sizes were for the earlier K x N grid.
ADD_ORDER <- c("estateagent", "adexec", "businessleader", "minister",   # low band
               "engineer", "judge", "police", "landlord",               # spread
               "councillor", "professor", "pollster", "charityceo")     # fill
profession_set <- function(k) {
  base <- setdiff(V3_TAGS, "ordinary")             # 12 professions
  stopifnot(k >= length(base), k - length(base) <= length(ADD_ORDER))
  c(base, head(ADD_ORDER, k - length(base)))
}

# The proximity question ("Do you, or does anyone in your close family, work as...") lists
# the 20 survey professions in PROFESSIONS order, then "None of these". Its export is the
# comma-separated positions ticked, so position i is PROXIMITY_TAGS[i].
# The question is cut in v5 (survey/v5_cuts.md); this is used only if it returns.
PROXIMITY_TAGS <- PROFESSIONS$tag[PROFESSIONS$tag %in% profession_set(20)]

# ---- 2. Response scales --------------------------------------------------------
# The Qualtrics build (build_qsf.py) uses a 5-point trust scale:
# 1 Not at all, 2 A little, 3 A moderate amount, 4 A lot, 5 Completely.
# NOTE: the AsPredicted draft says 1-7. Decision of 14 Dec 2026: keep 5 points and fix
# the draft (code/README.md, "Known limits").
TRUST_LEVELS <- 5
HELP_LEVELS <- 7   # Harm a great deal ... Help a great deal

# ---- 3. Simulation parameters (fake data only) -----------------------------------
# Ratings come from a latent normal score cut into categories.
#   latent = mu_profession + human/AI gap + participant effects + residual
# mu_profession is set so that P(rating >= 3 "A moderate amount") equals the Ipsos share
# (Cameron's suggestion to binarise at 3). All values below are ASSUMPTIONS for fake
# data. The pilot exists to measure them.
SIM_DEFAULTS <- list(
  cuts = c(-0.9, 0, 0.9, 1.8),   # latent thresholds for 1|2, 2|3, 3|4, 4|5
  sd_intercept = 0.5,            # participant's general trust level
  sd_gap = 0.4,                  # participant's own human-AI gap
  sd_resid = 0.8,                # rating-level noise
  sd_gap_prof = 0.10,            # profession-specific gap not explained by trust level
  h3 = 0.10,                     # gap shrinks by this per 1 SD of positive AI attitude
  ai_attitude_main = 0.15,       # AI attitude raises all ratings by this per SD
  p_attn_fail = 0.04,
  p_unfinished = 0.05,
  p_duplicate = 0.01,
  p_recaptcha_error = 0.01,      # Q_RecaptchaStatus not "complete"; Qualtrics sets score 1
  # Profession attributes (new H4). The simulator draws five latent attributes;
  # to_qualtrics() exports the four the v5 survey asks (not pers; see V5_CUT_COLS).
  # Each attribute rating is a latent normal cut into 1-5:
  #   latent = attr_mu[profession] + person level + person x profession deviation.
  # attr_mu = attr_load x (standardised human trust of the profession) + profession noise.
  # Self-interest falls with trust; warmth, competence and objectivity rise with it;
  # need for personalisation is unrelated. ASSUMPTIONS for fake data.
  attr_load = c(si = -0.6, warm = 0.5, comp = 0.6, obj = 0.5, pers = 0.0),
  sd_attr_prof = 0.4,            # profession-level attribute noise
  sd_attr_person = 0.4,          # participant's general level on each attribute
  sd_attr_dev = 0.7,             # participant x profession deviation (drives H4)
  attr_cuts = c(-1.5, -0.5, 0.5, 1.5),
  # A participant's own self-interest deviation lowers human AND AI trust by attr_main
  # (per latent SD). H4 adds h4 to the AI rating only, so the gap shrinks by h4 per SD.
  # Warmth and competence deviations raise both ratings by attr_main_other; no gap effect.
  attr_main = -0.20,
  attr_main_other = 0.10,
  h4 = 0.0,
  priming = 0.0                  # shift in all trust ratings when attributes come first
)

# ---- 4. Scenarios: the assumed human-AI gaps ---------------------------------------
# Gap scenarios on the latent scale (in latent SD units, total latent SD about 1).
# gap_j = g0 + g1 * (centred human latent mean of profession j).
# g1 > 0 means the penalty grows with human trust (H2 slope < 1); with g0 small the
# gap turns negative (AI boost) for the least trusted professions.
SCENARIOS <- list(
  null        = list(g0 = 0.00, g1 = 0.0),
  constant    = list(g0 = 0.30, g1 = 0.0),
  compression = list(g0 = 0.30, g1 = 0.3),
  flip        = list(g0 = 0.10, g1 = 0.5),
  # small effects, to find where K and N start to matter (added after the first grid,
  # where every assumed effect was detected at every K and N)
  small       = list(g0 = 0.10, g1 = 0.10, h3 = 0.04, h4 = 0.05)
)
# H4 values used in the simulations: 0 (null, size check) and 0.05 latent SD per latent SD
# of a participant's self-interest deviation ("small"). The compression scenario keeps
# h4 = 0. Set with set_scenario(name, list(h4 = ...)).

# ---- 5. v5 cuts in the fake export ---------------------------------------------------
# Items cut from the survey in v5 (16 Dec 2026; survey/v5_cuts.md), as patterns over the
# export tags. to_qualtrics() drops the columns that match, so the fake export has the v5
# shape. Remove a pattern to simulate that item again (the matching name in
# survey/build_qsf.py is CUT_V5). ai_advice and the open questions were never simulated.
V5_CUT_COLS <- c("^H_ipsos_", "^crt_", "^cmq_", "^vax_", "^tax_spend$", "^proximity$",
                 "^attr_pers_")

# The parameter list for one scenario: SIM_DEFAULTS, then the scenario's values, then
# any overrides, e.g. set_scenario("small", list(h4 = 0)).
set_scenario <- function(name, overrides = list()) {
  modifyList(modifyList(SIM_DEFAULTS, SCENARIOS[[name]]), overrides)
}
