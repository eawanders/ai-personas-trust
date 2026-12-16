# The pre-registered models, as functions, so the analysis scripts and the power grid
# run exactly the same code. Sourced by 03, 04, 05 and code/power/; reads and writes
# nothing. Each model takes the `ratings` table from clean.R (or simulate_long()).
#
# Order of the file: helpers, then H1, H2, H3, then the exploratory and robustness
# models, then H4 and the other attribute models.
#
# Coding (AsPredicted draft, Q5): human = 1 for the human rating, 0 for the AI persona,
# so the coefficient on `human` is the human-AI gap. Profession is sum-coded (each
# profession's effect is a deviation from the mean of all professions), so that
# coefficient is the equal-weighted average gap across professions, not the gap for one
# reference profession. The ordinary-person / AI-assistant baseline pair is left out of
# every pooled model.
#
# Some models code a two-level variable as +1/2 and -1/2 instead of 1 and 0 (human_c in
# H2; ai_first, attr_first_c). Then the other terms are estimated at the average of the
# two levels, not at one of them, and the coefficient is still the difference between
# the two levels.

# ---- 0. Helpers ------------------------------------------------------------------

suppressPackageStartupMessages({ library(lme4); library(lmerTest) })

# The rows every pooled model uses: the professions only (no baseline pair), with
# profession sum-coded as described above.
pooled <- function(ratings) {
  d <- ratings |> filter(profession != "ordinary")
  d$profession <- factor(d$profession)
  contrasts(d$profession) <- contr.sum(nlevels(d$profession))
  d
}

LMER_CTRL <- lmerControl(calc.derivs = FALSE)

# fast = TRUE: lme4 with a normal approximation for p (used in the power grid, where df
# are in the thousands). fast = FALSE: lmerTest with Satterthwaite df (the real analysis).
fit_lmer <- function(formula, d, fast = FALSE) {
  if (fast) lme4::lmer(formula, data = d, control = LMER_CTRL)
  else lmerTest::lmer(formula, data = d, control = LMER_CTRL)
}

# One coefficient as a one-row table: estimate, SE, p and a normal-theory 95% CI.
# p is the Satterthwaite t p-value when the fit has one, else the normal approximation.
coef_row <- function(fit, term) {
  s <- summary(fit)$coefficients
  est <- s[term, "Estimate"]; se <- s[term, "Std. Error"]
  p <- if ("Pr(>|t|)" %in% colnames(s)) s[term, "Pr(>|t|)"] else 2 * pnorm(-abs(est / se))
  tibble(term = term, estimate = est, se = se, p = p,
         lo = est - 1.96 * se, hi = est + 1.96 * se)
}

# ---- 1. H1: the average human-AI gap ----------------------------------------------
# dv ~ human * profession + (1 + human | participant)
# In words: each profession has its own human and AI-persona mean (fixed effects); each
# participant gets their own baseline trust and their own human-AI gap (random intercept
# and random slope on human). H1 is the `human` coefficient: the average gap. Supported
# if > 0 with p < .05.
fit_h1 <- function(ratings, dv = "trust", fast = FALSE) {
  f <- as.formula(paste(dv, "~ human * profession + (1 + human | pid)"))
  fit_lmer(f, pooled(ratings), fast)
}
# The H1 test row: the `human` coefficient.
h1_result <- function(fit) coef_row(fit, "human")

# ---- 2. H2: the gap is larger for more trusted professions --------------------------
# Decision of 14 Dec 2026 (#7, #8): one claim, tested on the latent scale.
#
# Profession-level predictor (htrust_c): each profession's mean HUMAN trust rating in the
# analysed sample, centred across the K professions. Chosen because
#   - it exists for every profession (musicians have no Ipsos figure, so an external
#     Ipsos predictor would drop one of the 20);
#   - with N >= 600 its sampling error is tiny next to the spread across professions
#     (SE about 0.03 against a between-profession SD about 0.8; reliability > 0.99), so
#     attenuation and the shared-error ("circularity") bias are negligible. The null and
#     constant-penalty size checks (power/h2_size_check.R) test this directly.
#   - a monotone transform of the predictor cannot create an interaction under a constant
#     latent gap, so using raw rather than latent means does not bias the test's size.
# The human ratings that define htrust_c are also outcomes. The shared sampling error is
# the circularity risk; it is of order var(mean error) / var(true means), about 0.001.
# H2 input: the professions only, with htrust_c, the ordered outcome y, and human_c.
# human_c is +1/2 (human) or -1/2 (AI persona) so the profession-level slope
# (htrust_c) is the effect at the midpoint of the two sides, and the random slopes on
# human_c are random gaps.
h2_data <- function(ratings, dv = "trust") {
  d <- ratings |> filter(profession != "ordinary", !is.na(.data[[dv]]))
  hm <- d |> filter(human == 1) |> group_by(profession) |>
    summarise(htrust = mean(.data[[dv]]), .groups = "drop") |>
    mutate(htrust_c = htrust - mean(htrust))
  d |> left_join(hm, by = "profession") |>
    mutate(y = factor(.data[[dv]], levels = seq_len(TRUST_LEVELS), ordered = TRUE),
           human_c = human - 0.5,            # +1/2 human, -1/2 AI persona
           pid = factor(pid), profession = factor(profession))
}

# NOT THE CONFIRMATORY TEST (superseded 16 Dec 2026 by fit_h2_twostage() below; its
# Wald test over-rejected). Kept so the size checks can be reproduced.
# One cumulative link mixed model (ordinal::clmm, probit link, Laplace).
#   y ~ human_c * htrust_c + (1 + human_c | pid) + (1 + human_c | profession)
# In words: the 1-5 rating is treated as a cut-up latent score, not as a number. Each
# participant and each profession gets their own baseline trust and their own human-AI
# gap; the H2 term asks whether the gap rises with the profession's human trust. The
# ordinal model is primary because on the raw 1-5 scale gaps shrink near the floor and
# ceiling, which can fake or hide an H2 slope.
# human_c:htrust_c > 0 <=> the human-minus-AI gap (latent SD units) grows with the
# profession's human trust. The profession random slope carries profession gaps not
# explained by htrust_c, so the test is effectively at the profession level (K = 20).
# Probit matches the latent-normal model the simulation assumes; logit is the
# link-sensitivity check (link = "logit").
# Warnings are kept on the fit (attr "warnings"). clmm fits a fixed-effects clm first for
# starting values; a "failed to converge" warning from that step is recorded, not fatal.
fit_h2_ordinal <- function(ratings, dv = "trust", link = "probit") {
  d <- h2_data(ratings, dv)
  w <- character(0)
  fit <- withCallingHandlers(
    ordinal::clmm(y ~ human_c * htrust_c + (1 + human_c | pid) + (1 + human_c | profession),
                  data = d, link = link),
    warning = function(e) { w <<- c(w, conditionMessage(e)); invokeRestart("muffleWarning") })
  attr(fit, "warnings") <- w
  attr(fit, "K") <- nlevels(d$profession)
  fit
}
# The H2 test row: the human_c:htrust_c coefficient, two p-values (see SIZE CHECK) and
# convergence diagnostics.
h2_ordinal_result <- function(fit) {
  s <- summary(fit)$coefficients
  term <- "human_c:htrust_c"
  est <- s[term, "Estimate"]; se <- s[term, "Std. Error"]
  # SIZE CHECK (15 Dec 2026; design memo v4_simulation_results.md, not in this
  # repository): the Wald z p-value rejects in 7.5% [5.3, 10.5] of 400 null/constant
  # samples at K = 20, N = 1,000: the clmm SE is about 9% too small. p_t_Km2 refers z
  # to t with K - 2 df instead; that gave 5.0% on the same samples but 7.5% on 400
  # fresh ones, so it is not a fix. fit_h2_twostage() below is the test that held its
  # size.
  K <- attr(fit, "K")
  tibble(term = term, estimate = est, se = se, p = s[term, "Pr(>|z|)"],
         p_t_Km2 = 2 * pt(-abs(est / se), K - 2),
         lo = est - 1.96 * se, hi = est + 1.96 * se,
         converged = fit$optRes$convergence == 0,
         max_grad = max(abs(fit$gradient)),
         warnings = paste(unique(attr(fit, "warnings")), collapse = "; "),
         method = sprintf("clmm (%s), participant + profession random intercepts and slopes",
                          fit$link))
}

# PRIMARY, the confirmatory H2 test (decision of 16 Dec 2026): TWO-STAGE, adopted after
# the clmm Wald test above over-rejected on fresh samples.
# Stage 1: one clmm with a separate latent gap per profession,
#   y ~ profession + profession:human_c + (1 + human_c | pid),
# so the floor does not distort the gaps. Stage 2: OLS of the K latent gaps on htrust_c,
# t with K - 2 df. Variation of the gaps across professions enters the stage-2 residual
# directly, so the SE no longer depends on estimating a profession random-slope variance
# from K = 20 professions. Unweighted: stage-1 SEs are near equal across professions.
# SIZE AND POWER (K = 20, probit; power/h2_size_check.R with method "twostage"):
#   size, N = 1,000, 200 samples each: null 5.0% [2.7, 9.0], constant penalty 7.0%
#   [4.2, 11.4], pooled 6.0%;
#   power, N = 1,500, 100 samples each: small 85% [77, 91], compression 100% [96, 100].
# The estimate is in residual-SD units per point of raw human trust, so it is larger
# than the simulation's g1 (latent units per latent unit): the mean estimate was 0.124
# for g1 = 0.1 and 0.381 for g1 = 0.3. The two scale factors (residual SD 0.8, raw
# means 0.94 points per latent unit) predict a ratio of 1.33; the observed ratio is 1.24
# to 1.27, and the mean estimate is 0 when g1 = 0.
# The size fits ran with nlminb's default limit and all stopped at 150 iterations; one
# dataset refitted with the limit below gave the same slope, SE and p to two decimals.
fit_h2_twostage <- function(ratings, dv = "trust", link = "probit") {
  d <- h2_data(ratings, dv)
  w <- character(0)
  fit <- withCallingHandlers(
    ordinal::clmm(y ~ profession + profession:human_c + (1 + human_c | pid),
                  data = d, link = link,
                  # nlminb's default limit of 150 iterations stops this model before it
                  # converges
                  control = ordinal::clmm.control(iter.max = 2000, eval.max = 4000)),
    warning = function(e) { w <<- c(w, conditionMessage(e)); invokeRestart("muffleWarning") })
  b <- coef(fit)
  gaps <- tibble(term = grep(":human_c$", names(b), value = TRUE)) |>
    mutate(profession = sub("^profession(.*):human_c$", "\\1", term),
           gap = b[term]) |>
    left_join(distinct(d, profession = as.character(profession), htrust_c),
              by = "profession")
  st2 <- lm(gap ~ htrust_c, data = gaps)
  s <- summary(st2)$coefficients["htrust_c", ]
  df <- nrow(gaps) - 2; q <- qt(0.975, df)
  tibble(term = "gap_on_htrust (latent)", estimate = s[1], se = s[2], p = s[4],
         lo = s[1] - q * s[2], hi = s[1] + q * s[2], df = df,
         converged = fit$optRes$convergence == 0,
         warnings = paste(unique(w), collapse = "; "),
         method = sprintf("two-stage: clmm (%s) per-profession gaps, then OLS on htrust_c",
                          fit$link))
}

# DESCRIPTION ONLY (pre-registration: no significance test): OLS of the K mean gaps on
# the K human means. gap_slope > 0 <=> gap larger for more trusted professions. It is not
# a test of H2: with a constant latent penalty, the floor of the 1-5 scale alone made it
# "significant" in 83.5% of simulated samples. The slope of AI on human means is
# 1 - gap_slope.
#
# profession_means(): one row per profession with its human mean, AI-persona mean and
# gap (human - AI). Also used by the figures.
profession_means <- function(ratings, dv = "trust") {
  ratings |> filter(profession != "ordinary") |>
    group_by(profession, human) |>
    summarise(m = mean(.data[[dv]], na.rm = TRUE), .groups = "drop") |>
    pivot_wider(names_from = human, values_from = m, names_prefix = "h") |>
    rename(human_mean = h1, ai_mean = h0) |>
    mutate(gap = human_mean - ai_mean)
}

# h2_linear(): gap_slope, then the AI-on-human slope, each with a 95% CI and no p-value.
# with_p = TRUE adds the OLS p-value for gap_slope; only the simulation checks in
# code/power/ use it, to measure how often this slope would mislead.
h2_linear <- function(ratings, dv = "trust", with_p = FALSE) {
  pm <- profession_means(ratings, dv)
  fit <- lm(gap ~ I(human_mean - mean(human_mean)), data = pm)
  s <- summary(fit)$coefficients[2, ]
  df <- nrow(pm) - 2; q <- qt(0.975, df)
  tibble(term = "gap_slope", estimate = s[1], se = s[2], p = if (with_p) s[4] else NA_real_,
         lo = s[1] - q * s[2], hi = s[1] + q * s[2],
         method = sprintf("OLS of profession gaps on human means (df = %d)", df)) |>
    bind_rows(tibble(term = "ai_on_human_slope (descriptive)", estimate = 1 - s[1],
                     se = s[2], p = NA_real_, lo = 1 - s[1] - q * s[2],
                     hi = 1 - s[1] + q * s[2], method = "= 1 - gap_slope"))
}

# ---- 3. H3: the gap depends on attitude to AI ----------------------------------------
# Adds the standardised AIAS-4 score and its interaction with human to the H1 model.
# In words: as H1, plus a shift in trust and a shift in the gap per 1 SD of AI attitude.
# 04_secondary_exploratory.R reuses fit_moderator() for the exploratory moderators.
# H3 (signed, decision #9): the gap (human - AI) decreases as AI attitudes become more
# positive, so human:aias_z < 0, whatever the sign of the average gap.
fit_moderator <- function(ratings, moderator = "aias_z", dv = "trust", fast = FALSE) {
  f <- as.formula(sprintf("%s ~ human * profession + human * %s + (1 + human | pid)",
                          dv, moderator))
  fit_lmer(f, pooled(ratings), fast)
}
# The H3 test row: the human x moderator coefficient.
moderator_result <- function(fit, moderator = "aias_z")
  coef_row(fit, paste0("human:", moderator))

# ---- 4. Exploratory and robustness models ------------------------------------------
# ---- Per-profession gaps (exploratory) ----
# Paired t-test per profession, two-sided, Holm-corrected across the K professions.
# One row per profession: mean gap, SE, p, p_holm and a 95% CI. A negative gap is an
# AI boost (the AI persona is trusted more).
per_profession_tests <- function(ratings, dv = "trust") {
  ratings |> filter(profession != "ordinary") |>
    select(pid, profession, human, all_of(dv)) |>
    pivot_wider(names_from = human, values_from = all_of(dv), names_prefix = "h") |>
    group_by(profession) |>
    summarise(
      gap = mean(h1 - h0, na.rm = TRUE),
      se = sd(h1 - h0, na.rm = TRUE) / sqrt(sum(!is.na(h1 - h0))),
      p = t.test(h1, h0, paired = TRUE)$p.value, .groups = "drop") |>
    mutate(p_holm = p.adjust(p, "holm"), lo = gap - 1.96 * se, hi = gap + 1.96 * se)
}

# ---- Human-AI correlation by profession (exploratory; Cameron's suggestion) ----
# For each profession, the correlation across participants between their human and
# AI-persona trust ratings: do people who trust the profession also trust its AI persona?
# The K correlations (Fisher z) are then regressed on the profession's mean human trust,
# t with K - 2 df. Caution: restricted range near the floor or ceiling of the 1-5 scale
# lowers a correlation by itself, so a slope can reflect where a profession sits on the
# scale and not only how closely the two ratings track each other.
human_ai_correlation <- function(ratings, dv = "trust") {
  per <- ratings |> filter(profession != "ordinary") |>
    select(pid, profession, human, all_of(dv)) |>
    pivot_wider(names_from = human, values_from = all_of(dv), names_prefix = "h") |>
    group_by(profession) |>
    summarise(n = sum(!is.na(h1) & !is.na(h0)),
              r = cor(h1, h0, use = "complete.obs"),
              human_mean = mean(h1, na.rm = TRUE), .groups = "drop") |>
    mutate(z = atanh(r), human_mean_c = human_mean - mean(human_mean))
  fit <- lm(z ~ human_mean_c, data = per)
  s <- summary(fit)$coefficients["human_mean_c", ]
  df <- nrow(per) - 2; q <- qt(0.975, df)
  list(by_profession = per,
       slope = tibble(term = "fisher_z_on_human_mean", estimate = s[1], se = s[2],
                      p = s[4], lo = s[1] - q * s[2], hi = s[1] + q * s[2], df = df))
}

# ---- Order contamination ----
# AI-block-first indicator, coded +1/2 (AI first) / -1/2 (human first), and its
# interaction with human. Primary sample: choice question after both rating blocks.
# The +1/2 coding keeps the `human` coefficient at the average of the two orders.
# human:ai_first is the change in the gap when the AI block comes first.
fit_order <- function(ratings, restrict = TRUE, fast = FALSE) {
  d <- ratings
  if (restrict) d <- d |> filter(choice_first == 0)
  d$ai_first <- ifelse(d$human_first == 1, -0.5, 0.5)
  fit_lmer(trust ~ human * profession + human * ai_first + (1 + human | pid), pooled(d), fast)
}

# ---- Proximity (exploratory) ----
# Cut in v5: 04_secondary_exploratory.R runs this only if the data have `close`.
# Does a participant show a different gap for a profession that they, or someone in their
# close family, works or worked in? `close` (clean.R) is 1 for those participant x
# profession pairs. The H1 model plus close and human x close; human:close is the change
# in the gap for a close profession.
fit_proximity <- function(ratings, fast = FALSE)
  fit_lmer(trust ~ human * profession + human * close + (1 + human | pid), pooled(ratings), fast)

# ---- Fact vs taste (exploratory RQ1) ----
# Decision of 15 Dec 2026: measured, not labelled. The fact-vs-taste test is the
# objectivity attribute ("How much is the work of [judges] based on facts that can be
# measured?"), within-participant centred, x human in the attributes-first half, as for H4.
# It is tested alone (not in the Holm family); see h4_and_exploratory_attributes().
# The low end mixes taste (artist) with values (priest), so report it as "perceived
# objectivity". The a priori fact/taste labels (PROFESSIONS$type) are no longer used.

# ---- Robustness for H1 (Cameron's point 14) ----
# (a) crossed random effects: profession as a random factor with its own gap;
# (b) cluster-robust (CR2) SEs by profession on an OLS with profession fixed effects.
fit_h1_crossed <- function(ratings, fast = FALSE)
  fit_lmer(trust ~ human + (1 + human | pid) + (1 + human | profession),
           ratings |> filter(profession != "ordinary"), fast)

# (b): the `human` row with CR2 SE and Satterthwaite df.
h1_cluster_robust <- function(ratings) {
  d <- pooled(ratings)
  fit <- lm(trust ~ human + profession, data = d)
  ct <- clubSandwich::coef_test(fit, vcov = "CR2", cluster = d$profession, coefs = "human")
  tibble(term = "human", estimate = ct$beta, se = ct$SE, df = ct$df_Satt, p = ct$p_Satt)
}

# ---- Choice (secondary) ----
# Does a participant's own gap for a profession predict choosing the human?
# Logistic mixed model: chose_human ~ own gap (human - AI trust) + choice-first order
# + profession, with a random intercept per participant.
fit_choice <- function(ratings, choices) {
  gaps <- ratings |> filter(profession != "ordinary") |>
    select(pid, profession, human, trust) |>
    pivot_wider(names_from = human, values_from = trust, names_prefix = "h") |>
    mutate(gap = h1 - h0)
  d <- choices |> filter(profession != "ordinary") |>
    inner_join(gaps |> select(pid, profession, gap), by = c("pid", "profession"))
  glmer(chose_human ~ gap + choice_first + profession + (1 | pid), data = d,
        family = binomial, control = glmerControl(calc.derivs = FALSE))
}

# ---- 5. H4 and the profession attributes (decision #2, new H4) --------------------
# Each participant rates the 20 professions on four attributes in v5: self-interest,
# warmth, competence and objectivity (1-5, "In your view, how..."; build_qsf.py). Need
# for personalisation was the fifth in v4 and is cut in v5 (16 Dec 2026;
# survey/v5_cuts.md). ATTRIBUTES maps the short code to the construct; attrs_in() gives
# the codes the data hold, so pers is analysed again if its columns return.
# Within-person predictor: the participant's rating minus their own mean over the 20
# professions. human x profession fixed effects stay in the model, so the H4 coefficient
# comes from person-by-profession variation (people who see bankers as more
# self-interested than other people do), not from the profession-level link between
# self-interest and trust, which H2 and the floor would confound.
# Self-interest is H4; objectivity is the fact-vs-taste test; the others (warmth and
# competence in v5) are exploratory, Holm-corrected among themselves.
ATTRIBUTES <- c(si = "self-interest", warm = "warmth", comp = "competence",
                obj = "objectivity", pers = "need for personalisation")
attrs_in <- function(ratings)
  names(ATTRIBUTES)[paste0("attr_", names(ATTRIBUTES)) %in% names(ratings)]

# Centring within person: adds attr_<code>_wc = the participant's rating minus their own
# mean over the professions. The mean is taken over human rows only, so each
# profession counts once (attribute ratings are repeated on the human and AI rows).
attr_within <- function(ratings) {
  ratings |> group_by(pid) |>
    mutate(across(any_of(paste0("attr_", names(ATTRIBUTES))),
                  ~ (.x - mean(.x[human == 1], na.rm = TRUE)), .names = "{.col}_wc")) |>
    ungroup()
}

# H4: in the attributes-first half, human:attr_si_wc < 0 (gap smaller, or reversed, for
# professions the participant sees as more self-interested).
# trust ~ human * profession + human * attr_<code>_wc + (1 + human | pid)
# In words: the H1 model, plus a shift in trust and a shift in the gap for each point a
# participant rates a profession above their own average on the attribute.
# Why the attributes-first half (restrict = TRUE): there the attributes are rated before
# any trust rating, so they cannot be shaped by the trust ratings. When they come after,
# participants may rate attributes to fit the trust they just gave (rationalisation; see
# the checks below).
fit_attribute <- function(ratings, attr = "si", restrict = TRUE, fast = FALSE) {
  d <- attr_within(ratings)
  if (restrict) d <- d |> filter(attr_first == 1)
  v <- paste0("attr_", attr, "_wc")
  f <- as.formula(sprintf("trust ~ human * profession + human * %s + (1 + human | pid)", v))
  fit_lmer(f, pooled(d), fast)
}
# The H4 test row (for attr = "si"): the human x within-person attribute coefficient.
attribute_result <- function(fit, attr = "si") coef_row(fit, paste0("human:attr_", attr, "_wc"))

# The attribute model for every attribute in the data, labelled with its role.
h4_and_exploratory_attributes <- function(ratings, fast = FALSE) {
  out <- bind_rows(lapply(attrs_in(ratings), function(a)
    attribute_result(fit_attribute(ratings, a, fast = fast), a) |>
      mutate(attribute = ATTRIBUTES[[a]])))
  # H4 (self-interest) is confirmatory and objectivity is the fact-vs-taste test, each
  # tested alone; the remaining attributes are Holm-corrected among themselves
  ex <- !out$attribute %in% c("self-interest", "objectivity")
  out$p_holm <- NA_real_
  out$p_holm[ex] <- p.adjust(out$p[ex], "holm")
  out$role <- ifelse(out$attribute == "self-interest", "H4 confirmatory",
              ifelse(out$attribute == "objectivity", "fact vs taste (exploratory, alone)",
                     sprintf("exploratory (Holm over %d)", sum(ex))))
  out
}

# ---- Checks on attribute position ----
# Priming check: do trust ratings, or the gap, differ by attribute position?
# attr_first_c is +1/2 (attributes first) / -1/2 (attributes last). Rows: the main
# effect on trust, then the effect on the gap.
fit_priming <- function(ratings, fast = FALSE) {
  d <- ratings |> mutate(attr_first_c = attr_first - 0.5)
  fit_lmer(trust ~ human * profession + human * attr_first_c + (1 + human | pid), pooled(d), fast)
}
priming_result <- function(fit)
  bind_rows(coef_row(fit, "attr_first_c"), coef_row(fit, "human:attr_first_c"))

# Rationalisation check (a): do attribute ratings differ by position? One rating per
# participant x profession (human rows only, to avoid double counting).
rationalisation_levels <- function(ratings, fast = FALSE) {
  d <- pooled(ratings |> filter(human == 1)) |> mutate(attr_first_c = attr_first - 0.5)
  bind_rows(lapply(attrs_in(ratings), function(a) {
    f <- as.formula(sprintf("attr_%s ~ attr_first_c + profession + (1 | pid)", a))
    coef_row(fit_lmer(f, d, fast), "attr_first_c") |> mutate(attribute = ATTRIBUTES[[a]])
  })) |> mutate(p_holm = p.adjust(p, "holm"))
}
# (b) does the attribute-gap link differ by position? Full sample, three-way term.
# A non-zero human x attribute x position term means the H4 link is not the same when
# the attributes come after the trust ratings.
rationalisation_link <- function(ratings, attr = "si", fast = FALSE) {
  d <- attr_within(ratings) |> mutate(attr_first_c = attr_first - 0.5)
  v <- paste0("attr_", attr, "_wc")
  f <- as.formula(sprintf(
    "trust ~ human * profession + human * %s * attr_first_c + (1 + human | pid)", v))
  coef_row(fit_lmer(f, pooled(d), fast), sprintf("human:%s:attr_first_c", v))
}
