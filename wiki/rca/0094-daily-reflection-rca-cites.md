# RCA: daily reflection prose refused because rca cites had no evidence (#4333)
<!-- Index: RCA: daily reflection rca cites || #4333, part of #1728 -->
Topics: workers testing

## Symptom
On 2026-12-30 05:11 the daily run posted facts only (secretary item 9151). The gate refused "(evidence 1: rca/0038-remote-ctl-bad-command.md line 7)": the bundle has 0 rca lines. A second refusal: the prose said "The Verify column median was 48.0 h" but facts.md says "Median hours in Verify: 48.0 (281 moves)" (a paraphrase).

## Cause chain (5 whys)
1. The gate found no rca line in evidence 1. Why: the writer prompt only asks "(evidence 1: FILE line N)", and the bundle holds only the day's facts files.
2. Why the #4101 form wiki/PATH.md:N never appeared: the prompt never asks for it; the #4101 tests wrote that form by hand.
3. Why no test caught it: no check ran the writer's real rules over a realistic draft and the gate.
4. The paraphrase: the prompt did not say to quote kept lines word for word.

## Fix
- post-daily-reflection.py rewrite_rca_cites: "(evidence N: rca/F line L)" becomes wiki/rca/F:L when line L of the day copy equals line L on main; wiki_cites then lists it.
- run-daily-reflection.py prompt: quote verbatim, cite wiki pages as wiki/PATH.md:N.
- Tests: modules/claude/daily-reflection/tests/test_post_daily_reflection.sh (end to end through main, mutation: dropping the rewrite fails it).
- Still open: a full writer-to-gate run; the next daily run shows it.

## Follow-up (#4340)
- The first gate test (posted text through tools/claim_gate.py and tools/check-claims, fake model that always says no) refused an exact quote: the gate's code pass strips only a plain "(evidence N)" tag, and a path:line entry loads as rows "N: text", so the whole-line rule never matches it. The fix above alone sent every rca quote to the model.
- Fix: post-daily-reflection.py number_wiki_tags. After the Evidence list is built, a line that is only a quote plus "(evidence N: wiki/rca/F:L)" becomes 'wiki/rca/F:L says: "TEXT" (evidence J)' (the #4133 form, checked in code by says_ok); any other such tag becomes "(evidence J)". J is the entry's number in the list.
- Test: an exact quote passes the real gate with no model "yes"; a paraphrase is judged and refused. Mutations: dropping number_wiki_tags or breaking says_ok fails the exact-quote test.
