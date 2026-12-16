"""Build the AI Personas Trust Pilot as a Qualtrics survey file (.qsf).

Where it sits: this writes the survey that produces the data. Each question's export
tag (e.g. H_trust_nurse, attr_si_judge, attn_1) becomes a column of the Qualtrics CSV
export, which code/R/clean.R reads. code/R/simulate.R writes fake data with the same
column names.

Reads: survey/materials/participant_information_sheet.html and debrief.html, and the
QUALTRICS_OWNER_ID environment variable. Writes: the .qsf file next to this script.
Standard library only.

The wording and flow follow the v3 research design memo (kept with the paper, not in
this repository), with the v4 changes of 14 Dec 2026 (20 professions, the attribute
grids, both attention checks before treatment) and the v5 cuts of 16 Dec 2026, which
bring the survey to about 20 minutes for the pilot (CUT_V5 below; v5_cuts.md). Run:

    python3 build_qsf.py            # writes ai_personas_trust_pilot.qsf

then import it in Qualtrics (Create project > Survey > From a file).

    python3 build_qsf.py --free     # writes ai_personas_trust_pilot_free.qsf

builds a preview that fits a free Qualtrics account (at most 30 questions, plain-text
wording, no page timers, no consent branch or Prolific redirect): the comprehension check has no
retry, left-right and political attention share a grid, attention check 1 is a row in
the AIAS-4 grid, and there is no demographics or domain-attitudes block. If they are
restored from CUT_V5, the CRT is one form question and the two open questions are one
form question. The full build is the version for the University licence.
"""

import json
import os
import re
import sys
from pathlib import Path

# ----- 1. Settings, professions and wording shared by several questions ------------
FREE = "--free" in sys.argv

# Qualtrics IDs are a prefix plus 15 alphanumerics; import reassigns them
SURVEY_ID = "SV_aiPersonaPilot1"
RESPONSE_SET = "RS_aiPersonaPilot1"
SURVEY_NAME = "AI Personas v5"

# v5 (decided with Mohsen, 16 Dec 2026): the items named here are left out, to bring the
# survey to about 20 minutes for the pilot. The code that builds each one is still below,
# behind this set. To bring an item back for the main study, remove its name. See
# v5_cuts.md for what each name covers, the minutes it saves and what used it.
CUT_V5 = {
    "ipsos",            # Ipsos yes/no grid, human sources (H_ipsos_*)
    "crt",              # reasoning puzzles (crt_1..3, crt_seen)
    "cmq",              # conspiracy mentality (cmq_1..5)
    "vaccines_tax",     # domain attitudes (vax_safe, vax_children, tax_spend)
    "proximity",        # works, or close family works, in a profession (proximity)
    "ai_advice",        # used a chatbot for advice (ai_advice_*)
    "open_questions",   # open_more, open_less
    "attr_pers",        # attribute grid: need for personalisation (attr_pers_*)
}
# One optional open question for the pilot only (pilot_feedback). No analysis uses it.
# Set to False for the main study.
PILOT_FEEDBACK = True
# Qualtrics's importer now rejects empty owner, creator and brand IDs (ESDEF10, Oct 2026);
# the owner ID is read from the environment so it stays out of the repository
OWNER_ID = os.environ.get("QUALTRICS_OWNER_ID", "UR_OWNERIDNOTSET")
BRAND_ID = "oii"
OUT = Path(__file__).with_name(
    "ai_personas_trust_pilot_free.qsf" if FREE else "ai_personas_trust_pilot.qsf")

# Prolific completion codes are set on the Prolific study page; replace before launch
COMPLETE_URL = "https://app.prolific.com/submissions/complete?cc=COMPLETE_CODE"
NO_CONSENT_URL = "https://app.prolific.com/submissions/complete?cc=NOCONSENT_CODE"

# (tag, human row, AI row, Ipsos %): twenty professions and the ordinary-person baseline,
# in Ipsos Veracity Index 2025 order (design v3, section 3.2; v4 adds eight Ipsos groups);
# musicians are not in the index. Tags and human rows match code/R/config.R PROFESSIONS.
SOURCES = [
    ("nurse", "A nurse", "An AI persona of a nurse", 92),
    ("engineer", "An engineer", "An AI persona of an engineer", 90),
    ("doctor", "A doctor", "An AI persona of a doctor", 85),
    ("teacher", "A teacher", "An AI persona of a teacher", 82),
    ("scientist", "A scientist", "An AI persona of a scientist", 81),
    ("judge", "A judge", "An AI persona of a judge", 78),
    ("artist", "An artist", "An AI persona of an artist", 73),
    ("ordinary", "The ordinary man or woman in the street",
     "An AI assistant (such as ChatGPT)", 61),
    ("priest", "A priest", "An AI persona of a priest", 55),
    ("civilservant", "A civil servant", "An AI persona of a civil servant", 52),
    ("police", "A police officer", "An AI persona of a police officer", 51),
    ("banker", "A banker", "An AI persona of a banker", 46),
    ("landlord", "A private residential landlord",
     "An AI persona of a private residential landlord", 34),
    ("estateagent", "An estate agent", "An AI persona of an estate agent", 32),
    ("businessleader", "A business leader", "An AI persona of a business leader", 31),
    ("journalist", "A journalist", "An AI persona of a journalist", 26),
    ("adexec", "An advertising executive", "An AI persona of an advertising executive", 16),
    ("minister", "A government minister", "An AI persona of a government minister", 14),
    ("politician", "A politician", "An AI persona of a politician", 9),
    ("influencer", "A social media influencer", "An AI persona of a social media influencer", 6),
    ("musician", "A musician", "An AI persona of a musician", None),
]

DEFINITION = (
    "<p>In this study, an <strong>AI persona</strong> is a computer program that answers "
    "questions in writing, like a chatbot. It is built on a large language model, the same "
    "kind of technology behind ChatGPT, and has been trained on large amounts of text written "
    "by people in one profession, such as their books, articles and advice, so that it answers "
    "in the way someone in that profession would.</p><p>For example, an AI persona of a nurse is "
    "an AI trained on what nurses have written, not a real nurse.</p><p>You will not talk to any AI "
    "persona in this study. We are asking for your views about them.</p>"
)
REMINDER = (
    "<p><em>Reminder: an AI persona is a computer program trained on text written by people in a "
    "profession, set up to answer as they would.</em></p>"
)

AGREE_4 = ["Strongly disagree", "Disagree", "Agree", "Strongly agree"]
# fully labelled 7-point agreement, as Kay & Slovic (2026) give the CMQ
AGREE_7 = ["Strongly disagree", "Disagree", "Somewhat disagree", "Neither agree nor disagree",
           "Somewhat agree", "Agree", "Strongly agree"]
PARTIES = ["Conservative", "Labour", "Liberal Democrat", "Scottish National Party (SNP)",
           "Plaid Cymru", "Green Party", "Reform UK"]
# BES p_gross_household bands
INCOME = ["Under £5,000 per year", "£5,000 to £9,999 per year", "£10,000 to £14,999 per year",
          "£15,000 to £19,999 per year", "£20,000 to £24,999 per year",
          "£25,000 to £29,999 per year", "£30,000 to £34,999 per year",
          "£35,000 to £39,999 per year", "£40,000 to £44,999 per year",
          "£45,000 to £49,999 per year", "£50,000 to £59,999 per year",
          "£60,000 to £69,999 per year", "£70,000 to £99,999 per year",
          "£100,000 to £149,999 per year", "£150,000 and over", "Don't know",
          "Prefer not to answer"]


# ----- 2. A small builder for Qualtrics question, block and flow elements -------
class Survey:
    """Collects questions and blocks in the shape the .qsf format expects. Question IDs
    (QID1, QID2...) and flow IDs (FL_2, FL_3...) are numbered in creation order."""

    def __init__(self):
        self.questions = []   # SQ survey elements
        self.blocks = []      # (block id, description, [element dicts])
        self.qn = 0
        self.flow_n = 1   # FL_1 is the root

    # ----- questions -------------------------------------------------------

    def _q(self, tag, text, qtype, selector, sub=None, **extra):
        self.qn += 1
        qid = f"QID{self.qn}"
        payload = {
            "QuestionText": text,
            "DataExportTag": tag,
            "QuestionType": qtype,
            "Selector": selector,
            "Configuration": {"QuestionDescriptionOption": "UseText"},
            "QuestionDescription": tag,
            # Default: "request response". A blank answer brings up one reminder, then the
            # participant may continue (decision of 15 Dec 2026). Items that need an answer
            # pass force=True; the optional open questions switch the reminder off.
            "Validation": {"Settings": (
                {"ForceResponse": "RequestResponse", "ForceResponseType": "RequestResponse",
                 "Type": "None"} if qtype in ("MC", "Matrix", "TE")
                else {"ForceResponse": "OFF", "Type": "None"})},
            "Language": [],
            "QuestionID": qid,
        }
        if sub:
            payload["SubSelector"] = sub
        payload.update(extra)
        self.questions.append({
            "SurveyID": SURVEY_ID, "Element": "SQ", "PrimaryAttribute": qid,
            "SecondaryAttribute": tag, "TertiaryAttribute": None, "Payload": payload,
        })
        return qid

    @staticmethod
    def _choices(labels):
        choices = {str(i): {"Display": lab} for i, lab in enumerate(labels, 1)}
        return choices, list(range(1, len(labels) + 1))

    def text(self, tag, html, display_logic=None):
        """A text-only item (no answer), e.g. the debrief."""
        extra = {"ChoiceOrder": [], "Choices": {}}
        if display_logic:
            extra["DisplayLogic"] = display_logic
        return self._q(tag, html, "DB", "TB", **extra)

    def mc(self, tag, text, labels, horizontal=False, force=False, exclusive=None,
           multi=False, display_logic=None, text_entry=None):
        """Multiple choice. Answers export as 1..n in the order of `labels`.
        exclusive / text_entry: 1-based positions of choices that clear the others or
        open a text box."""
        choices, order = self._choices(labels)
        for i in exclusive or []:
            choices[str(i)]["ExclusiveAnswer"] = True
        for i in text_entry or []:
            choices[str(i)]["TextEntry"] = "true"
        selector = "MAVR" if multi else ("SAHR" if horizontal else "SAVR")
        extra = {"Choices": choices, "ChoiceOrder": order}
        if display_logic:
            extra["DisplayLogic"] = display_logic
        qid = self._q(tag, text, "MC", selector, "TX", **extra)
        if force:
            self.questions[-1]["Payload"]["Validation"]["Settings"].update(
                {"ForceResponse": "ON", "ForceResponseType": "ON"})
        return qid

    def matrix(self, tag, text, rows, cols, randomise=False, row_tags=None, flip_cols=False):
        """A grid: one row per item, one answer scale. row_tags name each row's export
        column (e.g. H_trust_nurse); answers export as 1..n in the order of `cols`."""
        choices, corder = self._choices(rows)
        answers, aorder = self._choices(cols)
        extra = {
            "Choices": choices, "ChoiceOrder": corder,
            "Answers": answers, "AnswerOrder": aorder,
            "ChoiceDataExportTags": (
                {str(i): t for i, t in enumerate(row_tags, 1)} if row_tags else False),
            "Configuration": {
                "QuestionDescriptionOption": "UseText", "TextPosition": "inline",
                "ChoiceColumnWidth": 30, "RepeatHeaders": "none", "WhiteSpace": "OFF",
                "MobileFirst": True,
            },
        }
        if randomise:
            extra["Randomization"] = {"Advanced": None, "Type": "All", "TotalRandSubset": ""}
        if flip_cols:
            # Qualtrics shows the columns in reverse order for a random half of
            # participants. Export codes do not change (as in the live v3 survey, 17 Nov).
            extra["AnswerRandomization"] = {"Advanced": None, "Type": "ScaleReversal",
                                            "ConsistentScaleReversal": True,
                                            "TotalRandSubset": ""}
        return self._q(tag, text, "Matrix", "Likert", "SingleAnswer", **extra)

    def essay(self, tag, text, single_line=False, force=False, optional=False):
        """A free-text answer box. optional=True: no reminder if left blank."""
        qid = self._q(tag, text, "TE", "SL" if single_line else "ESTB",
                      ChoiceOrder=[], Choices={})
        if optional:
            self.questions[-1]["Payload"]["Validation"]["Settings"] = {
                "ForceResponse": "OFF", "Type": "None"}
        if force:
            self.questions[-1]["Payload"]["Validation"]["Settings"].update(
                {"ForceResponse": "ON", "ForceResponseType": "ON"})
        return qid

    def form(self, tag, text, fields):
        """One text-entry question with a labelled box per (export tag, label)."""
        choices = {str(i): {"Display": lab} for i, (_, lab) in enumerate(fields, 1)}
        return self._q(tag, text, "TE", "FORM", ChoiceOrder=list(range(1, len(fields) + 1)),
                       Choices=choices,
                       ChoiceDataExportTags={str(i): t for i, (t, _) in enumerate(fields, 1)})

    def timing(self, tag, display_logic=None):
        """A hidden page timer (first click, last click, page submit, click count).
        The free build has none."""
        if FREE:
            return None
        extra = {"Choices": {"1": {"Display": "First Click"}, "2": {"Display": "Last Click"},
                             "3": {"Display": "Page Submit"}, "4": {"Display": "Click Count"}},
                 "ChoiceOrder": [], "DefaultChoices": False}
        if display_logic:
            extra["DisplayLogic"] = display_logic
        return self._q(tag, "Timing", "Timing", "PageTimer", **extra)

    # ----- blocks and flow -------------------------------------------------

    def block(self, description, items):
        """items: question ids, or "|" for a page break."""
        bid = f"BL_{len(self.blocks) + 1:02d}{'x' * 13}"
        elements = [{"Type": "Page Break"} if it == "|" else {"Type": "Question", "QuestionID": it}
                    for it in items if it is not None]
        self.blocks.append((bid, description, elements))
        return bid

    def fid(self):
        self.flow_n += 1
        return f"FL_{self.flow_n}"


# ----- 3. Helpers: ethics documents, plain text, display and branch logic --------
def ethics_doc(name, stop=None):
    """Body of an ethics document (materials/<name>, copied from the ethics application), so the survey shows exactly the text
    submitted with the ethics application. Headings become bold paragraphs; the version line
    is dropped; everything from `stop` onwards is left out."""
    body = (Path(__file__).parent / "materials" / name).read_text()
    body = body.split("<body>", 1)[1].split("</body>", 1)[0]
    if stop:
        body = body.split(stop, 1)[0]
    body = re.sub(r"<br>\s*<strong>Version:</strong>[^<]*", "", body)
    body = re.sub(r"<h[12]>(.*?)</h[12]>", r"<p><strong>\1</strong></p>", body)
    return re.sub(r"\n\s*", " ", body).strip()


def plain(html):
    """Plain-text version of question HTML, for free accounts."""
    text = re.sub(r"</p>\s*(?=\S)", "\n\n", html)
    text = re.sub(r"<br\s*/?>", " ", text)
    return re.sub(r"<[^>]+>", "", text).strip()


def strip_html(questions):
    for q in questions:
        p = q["Payload"]
        p["QuestionText"] = plain(p["QuestionText"])
        for key in ("Choices", "Answers"):
            for c in (p.get(key) or {}).values():
                c["Display"] = plain(c["Display"])


def not_consented(qid):
    """Branch logic: the consent statement (choice 1) was not chosen."""
    loc = f"q://{qid}/SelectableChoice/1"
    return {"0": {"0": {
        "LogicType": "Question", "QuestionID": qid, "QuestionIsInLoop": "no",
        "ChoiceLocator": loc, "Operator": "NotSelected", "QuestionIDFromLocator": qid,
        "LeftOperand": loc, "Type": "Expression", "Description": "",
    }, "Type": "If"}, "Type": "BooleanExpression"}


def selected(qid, choice, operator="Selected"):
    """Display or branch logic on one choice of a multiple-choice question."""
    loc = f"q://{qid}/SelectableChoice/{choice}"
    return {"0": {"0": {
        "LogicType": "Question", "QuestionID": qid, "QuestionIsInLoop": "no",
        "ChoiceLocator": loc, "Operator": operator, "QuestionIDFromLocator": qid,
        "LeftOperand": loc, "Type": "Expression", "Description": "",
    }, "Type": "If"}, "Type": "BooleanExpression", "inPage": False}


def field_expr(field, value, operator="EqualTo"):
    """One condition on an embedded data field, e.g. def_shown != 1."""
    return {
        "LogicType": "EmbeddedField", "LeftOperand": field, "Operator": operator,
        "RightOperand": value, "_HiddenExpression": False, "Type": "Expression",
        "Description": f"If {field} {operator} {value}",
    }


def definition_not_shown(also=None):
    """Display logic: the AI-persona definition has not been shown yet (and `also`)."""
    group = {"0": field_expr("def_shown", "1", "NotEqualTo"), "Type": "If"}
    if also:
        group["1"] = {**also, "Conjuction": "And"}
    return {"0": group, "Type": "BooleanExpression", "inPage": False}


# ----- 4. The survey, in the order participants meet it, then the flow ----------
def build():
    """Build every question and block, the randomised flow, and write the .qsf."""
    s = Survey()
    tags = [t for t, *_ in SOURCES]
    humans = [h for _, h, _, _ in SOURCES]
    ais = [a for _, _, a, _ in SOURCES]
    trust5 = ["Not at all", "A little", "A moderate amount", "A lot", "Completely"]
    # 5 labelled points for one-way (unipolar) scales, 7 for two-way (bipolar) ones
    help7 = ["Harm a great deal", "Harm a moderate amount", "Harm a little",
             "Neither help nor harm", "Help a little", "Help a moderate amount",
             "Help a great deal"]
    # Labels as in the live v3 survey after Mohsen's review of 17 Nov 2026 and as in the
    # pre-registration. Export codes stay 1 / 2 / 3 (code/R/clean.R).
    ipsos = ["Trust them to tell the truth", "Do not trust them to tell the truth", "Don't know"]
    zero10 = [str(i) for i in range(11)]

    def ends(lo, hi):
        """0-10 buttons with the meaning of each end under 0 and 10."""
        return [f"0<br>{lo}"] + [str(i) for i in range(1, 10)] + [f"10<br>{hi}"]

    # ----- consent ----------------------------------------------------------
    consent = s.mc(
        "consent",
        ethics_doc("participant_information_sheet.html", stop="<h2>Consent</h2>")
        + "<p><strong>Consent</strong></p><p>If you do not wish to take part, choose the "
        "second option and you will be returned to Prolific.</p>",
        ["I confirm that I am 18 years of age or over, that I have read and understood the "
         "information above, and that I agree to take part in this study, including my answers "
         "about my political views, ethnic group and religion being collected and used for this "
         "research as described above.",
         "I do not wish to take part."],
        force=True)
    b_consent = s.block("Consent", [consent])

    # ----- covariates (each block shown in random order) --------------------
    cov = {}
    t = s.timing("t_cov_ai")
    cov["AI attitudes"] = s.block("Covariates: AI attitudes", [
        t,
        s.matrix("aias", "<p>Below you will find sentences about the attitude toward Artificial "
                 "Intelligence (AI). How much do you agree with each?</p>",
                 ["I believe that AI will improve my life", "I believe that AI will improve my work",
                  "I think I will use AI technology in the future",
                  "I think AI technology is positive for humanity"]
                 + (["To show you are reading carefully, please select 1 for this row"]
                    if FREE else []),
                 ["1<br>Not at all"] + [str(i) for i in range(2, 10)] + ["10<br>Completely agree"],
                 randomise=True,
                 row_tags=["aias_1", "aias_2", "aias_3", "aias_4"] + (["attn_1"] if FREE else [])),
        s.mc("ai_trust", "In general, how much do you trust AI systems to tell the truth?",
             trust5, horizontal=True),
        "|",
        s.mc("ai_use", "How often do you use AI chatbots (for example ChatGPT, Gemini or Copilot)?",
             ["Never", "Less than monthly", "Monthly", "Weekly", "Daily"]),
        *([] if "ai_advice" in CUT_V5 else [
            s.matrix("ai_advice", "Have you ever used an AI chatbot for advice about:",
                     ["Your health", "Money or finances", "Politics or voting"], ["Yes", "No"],
                     randomise=True,
                     row_tags=["ai_advice_health", "ai_advice_money", "ai_advice_politics"])]),
        s.mc("ai_know", "How much do you feel you know about how AI chatbots work?",
             ["1<br>Nothing at all", "2", "3", "4", "5<br>A great deal"], horizontal=True),
    ])

    t = s.timing("t_cov_pol")
    # BES partyId wording and options, plus "Prefer not to say" (political views are special
    # category data); "Other party" opens a text box, as BES's partyIdOth does
    pid = s.mc("party_id", "Generally speaking, do you think of yourself as Labour, Conservative, "
               "Liberal Democrat or what?", PARTIES + [
                   "Other party (please say which)", "No – none", "Don't know",
                   "Prefer not to say"], text_entry=[len(PARTIES) + 1])
    voted = s.mc("voted_2024", "Talking to people about the General Election on July 4th, we have "
                 "found that a lot of people didn't manage to vote. How about you? Did you manage "
                 "to vote in the General Election?", ["Yes, voted", "No, did not vote", "Don't know", "Prefer not to say"])
    vote = s.mc("vote_2024", "Which party did you vote for?", PARTIES + [
        "An independent candidate", "Other (please say which)", "Prefer not to say"],
        display_logic=selected(voted, 1), text_entry=[len(PARTIES) + 2])
    cov["Political"] = s.block("Covariates: political", [
        t, pid, voted, vote, "|",
        *([s.matrix("left_right_attention", "Please answer each on the 0-10 scale.",
                    ["In politics people sometimes talk of left and right. Where would you place "
                     "yourself? (0 = Left, 10 = Right)",
                     "How much attention do you generally pay to politics? (0 = Pay no attention, "
                     "10 = Pay a great deal of attention)"],
                    zero10 + ["Don't know", "Prefer not to say"], row_tags=["left_right", "pol_attention"])]
          if FREE else [
            s.mc("left_right", "In politics people sometimes talk of left and right. Where would "
                 "you place yourself on the following scale? (0 = Left, 10 = Right)",
                 ends("Very left", "Very right") + ["Don't know", "Prefer not to say"],
                 horizontal=True),
            s.mc("pol_attention", "How much attention do you generally pay to politics? "
                 "(0 = Pay no attention, 10 = Pay a great deal of attention)",
                 ends("Pay no attention", "Pay a great deal of attention")
                 + ["Don't know", "Prefer not to say"], horizontal=True)]),
    ])

    t = s.timing("t_cov_trust")
    cov["General trust"] = s.block("Covariates: general trust", [
        t,
        s.mc("social_trust", "Generally speaking, would you say that most people can be trusted, "
             "or that you can't be too careful in dealing with people? (0 = You can't be too "
             "careful, 10 = Most people can be trusted)",
             ends("You can't be too careful", "Most people can be trusted"), horizontal=True),
        s.matrix("inst_trust", "Please tell us on a score of 0-10 how much you personally trust "
                 "each of the following. 0 means you do not trust it at all, and 10 means you have "
                 "complete trust.", ["The UK Government", "The NHS", "The news media", "Scientists"],
                 ["0<br>No trust at all"] + [str(i) for i in range(1, 10)] + ["10<br>Complete trust"],
                 randomise=True,
                 row_tags=["trust_gov", "trust_nhs", "trust_media", "trust_scientists"]),
    ])

    profs = [h for tg, h, _, _ in SOURCES if tg != "ordinary"]
    if "proximity" not in CUT_V5:
        t = s.timing("t_cov_prox")
        cov["Proximity"] = s.block("Covariates: proximity", [
            t,
            s.mc("proximity", "Do you, or does anyone in your close family, work (or used to "
                 "work) as any of the following? Select all that apply.",
                 profs + ["None of these"], multi=True, exclusive=[len(profs) + 1]),
        ])

    # left out of the free build, to make room under its 30-question cap for the two
    # attribute grids
    if not FREE and "vaccines_tax" not in CUT_V5:
        t = s.timing("t_cov_domain")
        cov["Domain attitudes"] = s.block("Covariates: domain attitudes", [
            t,
            s.matrix("vaccines", "How much do you agree or disagree with the following?",
                     ["Overall I think vaccines are safe.",
                      "Vaccines are important for children to have."],
                     ["Strongly agree", "Tend to agree", "Do not know", "Tend to disagree",
                      "Strongly disagree"], randomise=True, row_tags=["vax_safe", "vax_children"]),
            s.mc("tax_spend", "Using the 0 to 10 scale below, where the end marked 0 means that "
                 "government should cut taxes a lot and spend much less on health and social services, "
                 "and the end marked 10 means that government should raise taxes a lot and spend much "
                 "more on health and social services, where would you place yourself on this scale?",
                 ends("Cut taxes a lot and spend much less", "Raise taxes a lot and spend much more")
                 + ["Don't know", "Prefer not to say"], horizontal=True),
        ])

    # CMQ and CRT share this block; each is built only if it is not in CUT_V5, and the
    # block only if at least one is.
    t = s.timing("t_cov_disp") if {"cmq", "crt"} - CUT_V5 else None
    disp_cmq = [] if "cmq" in CUT_V5 else [
        s.matrix("cmq", "How much do you agree or disagree with each of the statements below? "
                 "I think that...",
                 ["many very important things happen in the world, which the public is never "
                  "informed about",
                  "politicians usually do not tell us the true motives for their decisions",
                  "government agencies closely monitor all citizens",
                  "events which superficially seem to lack a connection are often the result of "
                  "secret activities",
                  "there are secret organizations that greatly influence political decisions"],
                 AGREE_7, randomise=True, row_tags=[f"cmq_{i}" for i in range(1, 6)])]
    disp_crt = [] if "crt" in CUT_V5 else [
        *([s.form("crt", "Please answer the following questions.", [
            ("crt_1", "If you're running a race and you pass the person in second place, what "
                      "place are you in? Please answer with a number."),
            ("crt_2", "A farmer had 15 sheep and all but 8 died. How many are left? Please answer with a number."),
            ("crt_3", "Emily's father has three daughters. The first two are named April and May. "
                      "What is the third daughter's name?")])] if FREE else []),
        *([] if FREE else [s.essay("crt_1", "If you're running a race and you pass the person in second place, what "
                "place are you in? Please answer with a number.", single_line=True),
        s.essay("crt_2", "A farmer had 15 sheep and all but 8 died. How many are left? Please answer with a number.",
                single_line=True),
        s.essay("crt_3", "Emily's father has three daughters. The first two are named April and "
                "May. What is the third daughter's name?", single_line=True)]),
        s.mc("crt_seen", "Have you seen any of the last three questions before?",
             ["Yes", "No", "Not sure"]),
    ]
    if disp_cmq or disp_crt:
        cov["Dispositions"] = s.block("Covariates: dispositions", [
            t, *disp_cmq, *(["|"] if disp_cmq and disp_crt else []), *disp_crt])

    # Both attention checks come before any rating or choice question (pre-treatment).
    # Both require an answer, so "failed" never means "skipped".
    # The free build keeps only attn_2, as before, under its 30-question cap.
    b_attn = s.block("Attention checks", [
        *([] if FREE else [
            s.mc("attn_1", "To show you are reading carefully, please select 'Strongly disagree' "
                 "for this statement.", AGREE_4, horizontal=True, force=True),
            "|"]),
        s.mc("attn_2", "I travel to work by swimming across the Atlantic Ocean every day.",
             AGREE_4, horizontal=True, force=True),
    ])

    # ----- AI persona definition and comprehension check ---------------------
    check_opts = ["A real nurse", "A nurse who uses AI tools",
                  "A computer program trained on text written by nurses, set up to answer as a "
                  "nurse would", "A website run by the NHS"]
    def definition_block(where):
        """One copy of the definition and check; Qualtrics allows each block once in the flow,
        so there is a copy before the choice block and one before the AI block, and whichever
        comes first is the one shown."""
        cc1 = s.mc(f"cc_1_{where}", DEFINITION + "<p><strong>Which of the following best "
                   "describes an AI persona of a nurse?</strong></p>", check_opts, force=True,
                   display_logic=definition_not_shown())
        cc2 = None if FREE else s.mc(f"cc_2_{where}", "<p>That is not quite right. Please read the description "
                   "again.</p>" + DEFINITION + "<p><strong>Which of the following best describes "
                   "an AI persona of a nurse?</strong></p>", check_opts, force=True,
                   display_logic=definition_not_shown(
                       selected(cc1, 3, "NotSelected")["0"]["0"]))
        return s.block(f"AI persona definition and check ({where})", [
            s.timing(f"t_def_{where}", display_logic=definition_not_shown()), cc1, "|", cc2])

    b_def_choice = definition_block("choice")
    b_def_ai = definition_block("ai")

    # ----- choice block ------------------------------------------------------
    b_choice = s.block("Choice", [
        s.timing("t_choice"),
        s.matrix("choice", REMINDER + "<p>For each of the following, suppose you wanted advice or "
                 "information of the kind they give. Would you rather ask the human or their AI "
                 "persona?</p><p>For the everyday-advice row, would you rather ask an ordinary "
                 "person or an AI assistant such as ChatGPT?</p>",
                 [h.replace("The ordinary man or woman in the street",
                            "Everyday advice (an ordinary person or an AI assistant)")
                  for h in humans],
                 ["The human", "The AI persona / AI assistant"], randomise=True, flip_cols=True,
                 row_tags=[f"choice_{tg}" for tg in tags]),
    ])

    # ----- rating grids: trust, Ipsos and help/harm for human sources; trust and
    # help/harm for AI personas. The Ipsos item is asked for human sources only
    # (pre-registration section 8; decision of 15 Dec 2026), and is cut in v5
    # (CUT_V5 "ipsos"). ------
    grids = {}
    for side, rows, pre in (("H", humans, ""), ("A", ais, REMINDER)):
        grids[(side, "T")] = s.block(f"{side}: trust", [
            s.timing(f"t_{side}_trust"),
            s.matrix(f"{side}_trust", pre + "How much do you trust each of the following to tell "
                     "the truth?", rows, trust5, randomise=True,
                     row_tags=[f"{side}_trust_{tg}" for tg in tags])])
        if side == "H" and "ipsos" not in CUT_V5:
          grids[(side, "I")] = s.block(f"{side}: Ipsos", [
              s.timing(f"t_{side}_ipsos"),
              s.matrix(f"{side}_ipsos", pre + "For each of the following, would you generally "
                       "trust them to tell the truth, or not?", rows, ipsos, randomise=True,
                       row_tags=[f"{side}_ipsos_{tg}" for tg in tags])])
        grids[(side, "S")] = s.block(f"{side}: help or harm", [
            s.timing(f"t_{side}_help"),
            s.matrix(f"{side}_help", pre + "How much do you think each of the following would "
                     "help or harm the people who go to them for advice or information?", rows,
                     help7, randomise=True, row_tags=[f"{side}_help_{tg}" for tg in tags])])

    # ----- profession attributes: four grids in v5 (five in v4) -------------------
    # The 20 human professions only (no AI personas, no baseline). Item wording agreed
    # 14 Dec (design/attribute_item_wording.md, not in this repository; options 1c, 2a,
    # 3a, 4a and 5a, own-view stem). v5 (16 Dec) cuts need for personalisation
    # (CUT_V5 "attr_pers");
    # 5 points, ends labelled as Fiske et al. (2002). Rows export as attr_<code>_<tag>
    # (si, warm, comp, obj, and pers if restored), which code/R/clean.R reads.
    attr_tags = [tg for tg in tags if tg != "ordinary"]
    attr5 = ["1<br>Not at all", "2", "3", "4", "5<br>Extremely"]
    attr_blocks = [
        s.block("Attributes: self-interest", [
            s.timing("t_attr_si"),
            s.matrix("attr_si", "In your view, how much does each of the following put their "
                     "own interests before the interests of the people they serve?", profs,
                     attr5, randomise=True, row_tags=[f"attr_si_{tg}" for tg in attr_tags])]),
        s.block("Attributes: objectivity", [
            s.timing("t_attr_obj"),
            s.matrix("attr_obj", "In your view, how much is the work of each of the following "
                     "based on facts that can be measured?", profs, attr5, randomise=True,
                     row_tags=[f"attr_obj_{tg}" for tg in attr_tags])]),
    ]
    # The free preview build (30-question cap) keeps self-interest and objectivity only.
    attr_blocks += [] if FREE else [
        s.block("Attributes: warmth", [
            s.timing("t_attr_warm"),
            s.matrix("attr_warm", "In your view, how warm is each of the following?", profs,
                     attr5, randomise=True, row_tags=[f"attr_warm_{tg}" for tg in attr_tags])]),
        s.block("Attributes: competence", [
            s.timing("t_attr_comp"),
            s.matrix("attr_comp", "In your view, how competent is each of the following?",
                     profs, attr5, randomise=True,
                     row_tags=[f"attr_comp_{tg}" for tg in attr_tags])]),
        *([] if "attr_pers" in CUT_V5 else [
            s.block("Attributes: need for personalisation", [
                s.timing("t_attr_pers"),
                s.matrix("attr_pers", "In your view, how much does each of the following need "
                         "to tailor what they do to each individual person?", profs, attr5,
                         randomise=True,
                         row_tags=[f"attr_pers_{tg}" for tg in attr_tags])])]),
    ]

    b_end = None if "open_questions" in CUT_V5 else s.block("Open questions", [
        s.timing("t_end"),
        *([s.form("open_ai", "You can mention particular professions. (optional)", [
            ("open_more", "What, if anything, would make you trust AI personas more?"),
            ("open_less", "What, if anything, would make you trust AI personas less?")])]
          if FREE else [
            s.essay("open_more", "What, if anything, would make you trust AI personas more? You "
                    "can mention particular professions. (optional)", optional=True),
            s.essay("open_less", "What, if anything, would make you trust AI personas less? You "
                    "can mention particular professions. (optional)", optional=True)]),
    ])
    # Pilot only: one optional question on the survey itself, after every substantive
    # question and before demographics.
    b_feedback = s.block("Pilot feedback", [
        s.essay("pilot_feedback", "Was anything in this survey unclear or difficult to "
                "answer? (optional)", optional=True),
    ]) if PILOT_FEEDBACK else None
    # left out of the free build, which has no room under its 30-question cap
    b_demog = None if FREE else s.block("Demographics", [
        s.timing("t_demog"),
        s.mc("gender", "Which of the following best describes your gender?",
             ["Woman", "Man", "Non-binary", "In another way (please say)", "Prefer not to say"],
             text_entry=[4]),
        # categories follow BES p_edlevel
        s.mc("education", "What is the highest qualification you have?",
             ["No qualifications", "Qualifications below GCSE level",
              "GCSEs, O levels or equivalent", "A levels, Scottish Highers or equivalent",
              "Undergraduate degree or equivalent", "Postgraduate degree",
              "Prefer not to say"]),
        s.mc("region", "Where in the UK do you live?",
             ["North East", "North West", "Yorkshire and the Humber", "East Midlands",
              "West Midlands", "East of England", "London", "South East", "South West",
              "Wales", "Scotland", "Northern Ireland"]),
        "|",
        # ONS 2021 Census high-level ethnic groups and religion question
        s.mc("ethnicity", "What is your ethnic group?",
             ["White", "Mixed or Multiple ethnic groups", "Asian, Asian British or Asian Welsh",
              "Black, Black British, Black Welsh, Caribbean or African", "Other ethnic group",
              "Prefer not to say"]),
        s.mc("religion", "What is your religion?",
             ["No religion", "Christian (all denominations)", "Buddhist", "Hindu", "Jewish",
              "Muslim", "Sikh", "Any other religion (please say which)", "Prefer not to say"],
             text_entry=[8]),
        s.mc("income", "Gross household income is the combined income of all those earners in a "
             "household from all sources, including wages, salaries, or rents and before tax "
             "deductions. What is your gross household income?", INCOME),
    ])
    # Demographics can be skipped with no reminder, as in the live v3 survey.
    for q in s.questions:
        if q["SecondaryAttribute"] in ("gender", "education", "region", "ethnicity",
                                       "religion", "income"):
            q["Payload"]["Validation"]["Settings"] = {"ForceResponse": "OFF", "Type": "None"}

    b_debrief = s.block("Debrief", [
        # the title makes sure the page is not mistaken for the consent page (17 Nov)
        s.text("debrief", "<p><strong>You have finished the survey: study debrief</strong></p>"
               + ethics_doc("debrief.html")),
    ])

    # ----- survey flow -------------------------------------------------------
    # Every block appears once. Nested randomisers set the order of the choice block vs
    # the ratings, of the human vs AI block, and of the three grids within each block; the
    # embedded fields record each participant's condition alongside Qualtrics's _DO fields.
    def blk(bid):
        # Qualtrics's flow calls the default (first) block "Block" and every other "Standard"
        kind = "Block" if bid == s.blocks[0][0] else "Standard"
        return {"Type": kind, "ID": bid, "FlowID": s.fid(), "Autofill": []}

    def setter(**values):
        return {"Type": "EmbeddedData", "FlowID": s.fid(), "EmbeddedData": [
            {"Description": k, "Type": "Custom", "Field": k, "VariableType": "String",
             "DataVisibility": {}, "AnalyzeText": False, "Value": v} for k, v in values.items()]}

    def group(description, flow):
        return {"Type": "Group", "FlowID": s.fid(), "Description": description, "Flow": flow}

    def randomiser(flow):
        return {"Type": "BlockRandomizer", "FlowID": s.fid(), "SubSet": len(flow),
                # simple randomisation, each order with equal probability (Cameron, 2 Dec);
                # EvenPresentation would balance counts instead (pre-registration section 3)
                "EvenPresentation": False, "Flow": flow}

    def grid_order(side):
        return randomiser([blk(grids[(side, g)]) for g in "TIS" if (side, g) in grids])

    flow = [
        {"Type": "EmbeddedData", "FlowID": s.fid(), "EmbeddedData": [
            {"Description": f, "Type": "Recipient", "Field": f, "VariableType": "String",
             "DataVisibility": {}, "AnalyzeText": False}
            for f in ("PROLIFIC_PID", "STUDY_ID", "SESSION_ID")]},
        blk(b_consent),
        # free accounts reject branches to a redirecting end of survey (HTTP 400/500)
        *([] if FREE else [{"Type": "Branch", "FlowID": s.fid(), "Description": "No consent",
         "BranchLogic": not_consented(consent), "Flow": [{
             "Type": "EndSurvey", "FlowID": s.fid(), "EndingType": "Advanced",
             "Options": {"Advanced": "true", "SurveyTermination": "Redirect",
                         "EOSRedirectURL": NO_CONSENT_URL}}]}]),
        randomiser([blk(b) for b in cov.values()]),
        blk(b_attn),
        # Attribute position (between participants, 50/50): the attribute grids come either
        # straight after the attention checks or after the core group. A randomiser over
        # the attribute group and the core group shows both, in random order, so each block
        # stays once in the flow. attr_first is "1" if the attributes came first, else empty.
        randomiser([
            group("Attributes", [
                randomiser([blk(b) for b in attr_blocks if b]), setter(attr_done="1"),
            ]),
            group("Core", [
                setter(attr_first="${e://Field/attr_done}"),
                randomiser([
                    group("Choice", [
                        blk(b_def_choice), setter(def_shown="1"),
                        blk(b_choice), setter(choice_done="1"),
                    ]),
                    group("Ratings", [
                        setter(choice_first="${e://Field/choice_done}"),
                        randomiser([
                            group("Human block", [grid_order("H"), setter(human_done="1")]),
                            group("AI block", [
                                setter(human_first="${e://Field/human_done}"),
                                blk(b_def_ai), setter(def_shown="1"),
                                grid_order("A"),
                            ]),
                        ]),
                    ]),
                ]),
                *([blk(b_end)] if b_end else []),
            ]),
        ]),
        *([blk(b_feedback)] if b_feedback else []),
        *([] if FREE else [blk(b_demog)]),
        blk(b_debrief),
        {"Type": "EndSurvey", "FlowID": s.fid()} if FREE else
        {"Type": "EndSurvey", "FlowID": s.fid(), "EndingType": "Advanced",
         "Options": {"Advanced": "true", "SurveyTermination": "Redirect",
                     "EOSRedirectURL": COMPLETE_URL}},
    ]

    blocks_payload = {
        str(i): {"Type": "Default" if i == 0 else "Standard", "Description": desc, "ID": bid,
                 "BlockElements": els, "Options": {"BlockLocking": "false",
                                                   "RandomizeQuestions": "false"}}
        for i, (bid, desc, els) in enumerate(s.blocks)
    }
    elements = [
        {"SurveyID": SURVEY_ID, "Element": "BL", "PrimaryAttribute": "Survey Blocks",
         "SecondaryAttribute": None, "TertiaryAttribute": None, "Payload": blocks_payload},
        {"SurveyID": SURVEY_ID, "Element": "FL", "PrimaryAttribute": "Survey Flow",
         "SecondaryAttribute": None, "TertiaryAttribute": None,
         "Payload": {"Type": "Root", "FlowID": "FL_1", "Flow": flow,
                     "Properties": {"Count": s.flow_n}}},
        {"SurveyID": SURVEY_ID, "Element": "SO", "PrimaryAttribute": "Survey Options",
         "SecondaryAttribute": None, "TertiaryAttribute": None, "Payload": {
             "BackButton": "false", "SaveAndContinue": "true", "SurveyProtection": "PublicSurvey",
             "BallotBoxStuffingPrevention": "false", "NoIndex": "Yes",
             # Fraud detection, as set in the live v3 survey on 17 Nov 2026. The exclusions
             # need the fields these add: Q_RecaptchaScore, Q_DuplicateRespondent.
             "RecaptchaV3": "true", "IncludeSecurityFields": True,
             "DetectDuplicateRespondents": True,
             "DetectDuplicateRespondentsDuration": "+30 days",
             "SecureResponseFiles": "true", "SurveyExpiration": "None",
             "SurveyTermination": "DefaultMessage", "Header": "", "Footer": "",
             "ProgressBarDisplay": "None", "PartialData": "No", "PartialDeletion": "+1 week",
             "PreviousButton": "", "NextButton": " → ", "SurveyTitle": SURVEY_NAME,
             "SurveyMetaDescription": "A University of Oxford research survey (Oxford Internet "
             "Institute) about how much people trust different professions and AI personas of "
             # v5 (16 Dec 2026): about 20 minutes (code/power/survey_length.R).
             # TODO: confirm against the pilot's timing data
             "those professions. It takes about 20 minutes.",
             "SurveyLanguage": "EN-GB", "ShowExportTags": "false"}},
        *s.questions,
        {"SurveyID": SURVEY_ID, "Element": "PROJ", "PrimaryAttribute": "CORE",
         "SecondaryAttribute": None, "TertiaryAttribute": "1.1.0",
         "Payload": {"ProjectCategory": "CORE", "SchemaVersion": "1.1.0"}},
        {"SurveyID": SURVEY_ID, "Element": "SCO", "PrimaryAttribute": "Scoring",
         "SecondaryAttribute": None, "TertiaryAttribute": None, "Payload": {
             "ScoringCategories": [], "ScoringCategoryGroups": [],
             "ScoringSummaryCategory": None, "ScoringSummaryAfterQuestions": 0,
             "ScoringSummaryAfterSurvey": 0, "DefaultScoringCategory": None,
             "AutoScoringCategory": None}},
        {"SurveyID": SURVEY_ID, "Element": "STAT", "PrimaryAttribute": "Survey Statistics",
         "SecondaryAttribute": None, "TertiaryAttribute": None,
         "Payload": {"MobileCompatible": True, "ID": "Survey Statistics"}},
        {"SurveyID": SURVEY_ID, "Element": "QC", "PrimaryAttribute": "Survey Question Count",
         "SecondaryAttribute": str(len(s.questions)), "TertiaryAttribute": None, "Payload": None},
        {"SurveyID": SURVEY_ID, "Element": "RS", "PrimaryAttribute": RESPONSE_SET,
         "SecondaryAttribute": "Default Response Set", "TertiaryAttribute": None, "Payload": None},
    ]
    qsf = {
        "SurveyEntry": {
            "SurveyID": SURVEY_ID, "SurveyName": SURVEY_NAME, "SurveyDescription": None,
            "SurveyOwnerID": OWNER_ID, "SurveyBrandID": BRAND_ID, "DivisionID": None,
            "SurveyLanguage": "EN-GB", "SurveyActiveResponseSet": RESPONSE_SET,
            "SurveyStatus": "Inactive", "SurveyStartDate": "0000-00-00 00:00:00",
            "SurveyExpirationDate": "0000-00-00 00:00:00",
            "SurveyCreationDate": "2026-10-18 00:00:00", "CreatorID": OWNER_ID,
            "LastModified": "2026-10-18 00:00:00", "LastAccessed": "0000-00-00 00:00:00",
            "LastActivated": "0000-00-00 00:00:00", "Deleted": None,
        },
        "SurveyElements": elements,
    }
    if FREE:
        strip_html(s.questions)
        if len(s.questions) > 30:
            sys.exit(f"free build has {len(s.questions)} questions; the free-account cap is 30")
    OUT.write_text(json.dumps(qsf, indent=1, ensure_ascii=False))
    print(f"{OUT.name}: {len(s.blocks)} blocks, {len(s.questions)} questions, "
          f"{s.flow_n} flow elements")


if __name__ == "__main__":
    build()
