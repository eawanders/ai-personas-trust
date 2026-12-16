# Survey length: count what one participant sees in v3 (K = 12), v4 (K = 20) and v5
# (K = 20 after the cuts of 16 Dec 2026; survey/v5_cuts.md), price each unit, and price
# the cuts. Counts follow survey/build_qsf.py. v4 is the survey of 14 Dec 2026
# (attributes, the LLM check since removed, K = 20); v5 is the survey as built now.
#   Rscript code/power/survey_length.R
# Sits beside the pipeline. Reads nothing. Writes code/_synthetic/length/items.csv and
# cuts.csv, and prints minutes per participant, v5 minutes per block and minutes saved
# per cut (made in v5, or still a candidate).
# Seconds per unit, three settings (fast / central / slow):
#   grid_row  3 / 4 / 7.5   fast = the v3 design memo's assumption (3 s a row); slow =
#                           Tourangeau, Couper & Conrad (2004): 8 agree-disagree items in
#                           a grid took 60 s (7.5 s an item), as reported in Couper et
#                           al. (2013, SSCR 31(3)). Central: ASSUMPTION. Our grids repeat
#                           one familiar scale many times, which should speed rows up.
#   single    6 / 8 / 12    slow = same sources, item-by-item layout: 99 s for 8 items
#                           (12.4 s) and 194 s for 16 (12.1 s). Fast, central: ASSUMPTION.
#   short_text 10 / 15 / 25 CRT answers and similar: ASSUMPTION.
#   open      15 / 30 / 60  optional open question, average over answerers and skippers:
#                           ASSUMPTION.
#   words     238 wpm       silent reading of non-fiction (Brysbaert 2019, J. Mem. Lang.
#                           109, 104047). Applied to the definition and reminders.
#   page      1 / 2 / 3     per page turn: ASSUMPTION.
#   consent and debrief: fixed 45 / 60 / 120 s and 15 / 30 / 60 s: ASSUMPTION (people skim;
#                           the information sheet is 1,100 words, 4.6 min at 238 wpm).
source("code/R/config.R")
# ---- 1. Seconds per unit (fast, central, slow), from the table above ----
SECS <- list(grid_row = c(3, 4, 7.5), single = c(6, 8, 12), short_text = c(10, 15, 25),
             open = c(15, 30, 60), page = c(1, 2, 3), consent = c(45, 60, 120),
             debrief = c(15, 30, 60), words = rep(60 / 238, 3))
DEF_WORDS <- 107; REMINDER_WORDS <- 24

# ---- 2. What one participant sees, at K professions ----
# v5 = TRUE: the items cut on 16 Dec 2026 count zero, four attribute grids in place of
# five, the pilot-only feedback question is added, and seven pages go (LLM check,
# proximity, domain, two dispositions pages, Ipsos grid, one attribute grid).
items <- function(K, v5 = FALSE) {
  R <- K + 1                       # grid rows: K professions + the baseline pair
  cut <- function(n) if (v5) 0 else n
  n_attr <- if (K <= 12) 0 else if (v5) 4 else 5
  tribble(
    ~block,            ~component,                         ~unit,        ~n,
    "Consent",         "information sheet + consent",      "consent",    1,
    "LLM check",       "LLM check, one word (v4 only)",    "short_text", cut(if (K > 12) 1 else 0),
    "AI attitudes",    "AIAS-4 grid",                      "grid_row",   4,
    "AI attitudes",    "ai_trust, ai_use, ai_know",        "single",     3,
    "AI attitudes",    "ai_advice grid (3 rows)",          "grid_row",   cut(3),
    "Political",       "party_id, voted, vote (70%)",      "single",     2.7,
    "Political",       "left_right, pol_attention",        "single",     2,
    "General trust",   "social_trust",                     "single",     1,
    "General trust",   "institutional trust grid",         "grid_row",   4,
    "Proximity",       "proximity multi-select",           "single",     cut(ceiling(K / 6)),
    "Domain",          "vaccines grid",                    "grid_row",   cut(2),
    "Domain",          "tax_spend",                        "single",     cut(1),
    "Dispositions",    "CMQ grid",                         "grid_row",   cut(5),
    "Dispositions",    "CRT (3 text) ",                    "short_text", cut(if (K > 12) 3 else 4),
    "Dispositions",    "crt_seen",                         "single",     cut(1),
    "Attention",       "attn_1 + attn_2 (both pre-treatment in v4)", "single", 2,
    "Definition",      "definition text",                  "words",      DEF_WORDS,
    "Definition",      "comprehension check (+15% retry)", "single",     1.15,
    "Choice",          "choice grid",                      "grid_row",   R,
    "Trust",           "trust grids, human + AI",          "grid_row",   2 * R,
    "Ipsos",           "Ipsos yes/no (v4: human only)",    "grid_row",   cut(if (K > 12) R else 2 * R),
    "Help/harm",       "help/harm grids, human + AI",      "grid_row",   2 * R,
    "Reminders",       "AI reminder above 3-4 AI grids",   "words",      4 * REMINDER_WORDS,
    "Attributes",      "attribute grids x K professions",  "grid_row",   n_attr * K,
    "Attributes",      "attribute instructions",           "words",      n_attr * 24,
    "Open",            "open_more, open_less (optional)",  "open",       cut(2),
    "Open",            "pilot_feedback (optional, pilot)", "open",       if (v5) 1 else 0,
    "Demographics",    "6 items",                          "single",     6,
    "Debrief",         "debrief",                          "debrief",    1,
    "Pages",           "page turns",                       "page",       if (K <= 12) 30 else if (v5) 33 else 40
  )
}

# ---- 3. Minutes per row at each speed, and totals ----
price <- function(tab) {
  for (s in 1:3) tab[[c("fast", "central", "slow")[s]]] <-
      tab$n * vapply(tab$unit, function(u) SECS[[u]][s], 0) / 60
  tab
}
v3 <- price(items(12)); v4 <- price(items(20)); v5 <- price(items(20, v5 = TRUE))
tot <- function(t) colSums(t[, c("fast", "central", "slow")])
cat("Minutes per participant (fast / central / slow)\n")
print(rbind(v3_K12 = tot(v3), v4_K20 = tot(v4), v5_K20 = tot(v5)), digits = 3)
cat("v5 minutes per block\n")
by_block <- v5 |> group_by(block) |> summarise(across(c(fast, central, slow), sum)) |>
  filter(central > 0) |> arrange(desc(central))
print(as.data.frame(by_block), digits = 2)

# ---- 4. Cuts: blocks or components removed from v4, minutes saved at each speed ----
# in_v5 marks the cuts made on 16 Dec 2026; the rest are candidates not taken. The
# minutes are for the items only: the seven page turns that go with the v5 cuts (0.23
# min central) and the added pilot question are in the v5 total above, not in these rows.
cuts <- list(
  "Ipsos grid (human)"              = v4$block == "Ipsos",
  "Help/harm grids (both)"          = v4$block == "Help/harm",
  "Attributes: need for personalisation grid" = NA,
  "Attributes: keep self-interest only" = NA,
  "Attributes: each person rates 10 of 20 professions" = NA,
  "Choice block"                    = v4$block == "Choice",
  "CRT + crt_seen"                  = v4$component %in% c("CRT (3 text) ", "crt_seen"),
  "ai_advice grid"                  = v4$component == "ai_advice grid (3 rows)",
  "Proximity"                       = v4$block == "Proximity",
  "Political block"                 = v4$block == "Political",
  "CMQ"                             = v4$component == "CMQ grid",
  "Domain (vaccines + tax)"         = v4$block == "Domain",
  "General trust block"             = v4$block == "General trust",
  "Open questions"                  = v4$block == "Open",
  "LLM check"                       = v4$block == "LLM check"
)
IN_V5 <- c("Ipsos grid (human)", "Attributes: need for personalisation grid",
           "CRT + crt_seen", "ai_advice grid", "Proximity", "CMQ",
           "Domain (vaccines + tax)", "Open questions", "LLM check")
attr_rows <- v4$component == "attribute grids x K professions"
saved <- bind_rows(lapply(names(cuts), function(nm) {
  m <- cuts[[nm]]
  s <- if (grepl("need for personalisation", nm)) tot(v4[v4$block == "Attributes", ]) / 5
       else if (nm == "Attributes: keep self-interest only") tot(v4[attr_rows, ]) * 4 / 5
       else if (grepl("10 of 20", nm)) tot(v4[attr_rows, ]) / 2
       else tot(v4[m, ])
  tibble(cut = nm, in_v5 = nm %in% IN_V5, fast = s[1], central = s[2], slow = s[3])
})) |> arrange(desc(in_v5), desc(central))
print(as.data.frame(saved), digits = 2)
dir.create("code/_synthetic/length", recursive = TRUE, showWarnings = FALSE)
write_csv(bind_rows(v3 |> mutate(version = "v3"), v4 |> mutate(version = "v4"),
                    v5 |> mutate(version = "v5")),
          "code/_synthetic/length/items.csv")
write_csv(saved, "code/_synthetic/length/cuts.csv")
