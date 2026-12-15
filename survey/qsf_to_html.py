"""Render the survey QSF as a readable HTML document for the ethics application.

Sits beside the survey builder: reads a .qsf written by build_qsf.py and writes one
HTML page that lists every block and question (page timers left out). Nothing else in
the repository reads its output. Standard library only.

    python3 qsf_to_html.py ai_personas_trust_pilot.qsf survey_questions.html
"""

import html
import json
import sys

# A fixed description of the v4 flow (build_qsf.py), printed above the questions for the
# ethics copy. Update it by hand whenever the flow in build_qsf.py changes.
FLOW_NOTE = """
<h2>Survey flow</h2>
<ol>
<li>Participant information sheet and consent (one statement). Anyone who does not choose
it is returned to Prolific.</li>
<li>A short check that the participant is a person: one question about a picture made of
text characters.</li>
<li>Six background blocks in random order: AI attitudes; political views; general trust;
proximity to the professions; domain attitudes; dispositions.</li>
<li>Two attention checks.</li>
<li>For half of participants, chosen at random: ratings of the 20 professions on five
qualities (self-interest, warmth, competence, objectivity, need for personalisation), one
grid per quality, grids and rows in random order.</li>
<li>In random order: (a) the choice block, and (b) the two rating blocks, themselves in random
order (human sources and AI personas; three grids for human sources, two for AI personas, in random order, rows in random
order). The description of AI personas and the understanding check appear once, immediately
before the first questions about AI personas.</li>
<li>Two optional open questions.</li>
<li>For the other half of participants: the five quality grids, as in step 5.</li>
<li>Demographics: gender, education, region, ethnic group, religion and household income.</li>
<li>Debrief, then return to Prolific.</li>
</ol>
<p>Page timers (not shown to participants) record time spent on each page.</p>
"""


def text(s):
    """Pass HTML through; escape plain text."""
    return s if "<" in s else html.escape(s)


def render(q):
    """One question as an HTML block: export tag, wording, then rows and scale or the
    choices. Timers render as nothing."""
    p = q["Payload"]
    if p["QuestionType"] == "Timing":
        return ""
    out = [f'<div class="q"><p class="tag">[{html.escape(p["DataExportTag"])}]</p>',
           f'<div>{text(p["QuestionText"])}</div>']
    choices = [p["Choices"][str(k)]["Display"] for k in p.get("ChoiceOrder", [])]
    if p["QuestionType"] == "Matrix":
        answers = [p["Answers"][str(k)]["Display"] for k in p["AnswerOrder"]]
        out.append("<p><em>Rows" + (" (random order)" if p.get("Randomization") else "")
                   + ":</em> " + "; ".join(text(c) for c in choices) + "</p>")
        out.append("<p><em>Scale:</em> " + " | ".join(text(a) for a in answers) + "</p>")
    elif p["QuestionType"] == "MC":
        kind = "Tick all that apply" if p["Selector"] == "MAVR" else "Choose one"
        boxed = [p["Choices"][str(k)].get("TextEntry") for k in p["ChoiceOrder"]]
        out.append(f"<p><em>{kind}:</em></p><ul>"
                   + "".join(f"<li>{text(c)}{' [text box]' if b else ''}</li>"
                             for c, b in zip(choices, boxed)) + "</ul>")
    elif p["QuestionType"] == "TE":
        if choices:
            out.append("<ul>" + "".join(f"<li>{text(c)} [text box]</li>" for c in choices)
                       + "</ul>")
        else:
            out.append("<p><em>[Text box]</em></p>")
    if p.get("DisplayLogic"):
        out.append('<p class="logic"><em>Shown only in some conditions (see flow).</em></p>')
    out.append("</div>")
    return "\n".join(out)


def main(src, dst):
    """Write dst: a heading, FLOW_NOTE, then each block's questions in block order."""
    qsf = json.load(open(src))
    els = qsf["SurveyElements"]
    qs = {e["PrimaryAttribute"]: e for e in els if e["Element"] == "SQ"}
    blocks = next(e for e in els if e["Element"] == "BL")["Payload"].values()
    parts = ['<!DOCTYPE html><html lang="en-GB"><head><meta charset="utf-8">',
             "<title>Survey questions</title></head><body>",
             "<h1>Survey questions: Trust in professions and their AI personas</h1>",
             "<p><strong>Version:</strong> 0.2, 27 October 2026. Exported from the Qualtrics "
             "survey; wording as participants see it.</p>", FLOW_NOTE]
    for b in blocks:
        parts.append(f"<h2>{html.escape(b['Description'])}</h2>")
        for el in b["BlockElements"]:
            if el["Type"] == "Question":
                parts.append(render(qs[el["QuestionID"]]))
    parts.append("</body></html>")
    open(dst, "w").write("\n".join(p for p in parts if p))


if __name__ == "__main__":
    main(*sys.argv[1:3])
