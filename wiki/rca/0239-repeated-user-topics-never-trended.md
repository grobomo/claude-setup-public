# RCA: the user repeated the same topics and nothing looked across their messages (#4994)
<!-- Index: RCA: repeated user topics never trended || fixed by the user-themes stage, dl-e5a8c0dc -->

Found: 2027-01-01, planner delegate dl-e5a8c0dc (card #4994). Follows decision 0303 (friction trend) and 0313 (sentiment scoring).

## Symptom
- Automation: the user asked for it on 3 days (2026-12-30, 2026-12-31, 2027-01-01), each time after a rule for it was already in the global CLAUDE.md.
- Compaction: the user asked to stop frequent auto-compaction on 2 days (2026-12-31, then 2027-01-01).
- Check: `grep -c "direct.chat\|CLAUDE.md\|MEMORY.md\|calibration" modules/claude/daily-reflection/*.py` gave 0 matches before #4994 (facts from the card).

## 5 whys
1. Why did the user repeat themselves? A written rule did not change behaviour.
2. Why was it not seen? Every correction gets its own RCA, but nothing compares corrections with each other.
3. Why? The daily reflection reads RCAs, lessons, Stop-hook loops and sentiment scores, never the user's own words.
4. Why did a rule with no enforcer look done? Nothing checks whether the same theme came back after the rule's date.
5. Why nothing caught it? No metric for "same theme asked again after a rule exists".

## Options
- A: prose rule "watch for repeats" (stopgap, no enforcer).
- B: one model call over all messages, and it edits CLAUDE.md (rejected: community opinion, Reddit threads named on the card, says never auto-edit; CLAUDE.md is "context, not enforced configuration", code.claude.com/docs/en/memory).
- C (chosen): scripts first (collect the user's words), a model clusters, a deterministic date check says "repeated", a separate skeptic call tries to disprove, at most 3 manager cards a run. The manager decides.

## Fix (#4994)
modules/claude/daily-reflection/: collect-user-words.py, user_themes.py, the themes stage in run-daily-reflection.py, a theme table and a weekly rule-file hygiene check in the post. Proof signal: a falling count in the theme table after an enforcer lands. Test: tests/test_user_themes.py.

Not done in this PR: the live-data run named in the card's "Done when" (a worker cannot read the manager's state folder).

## System that prevents it
Enforced by: modules/claude/daily-reflection/user_themes.py
Proof signal: themes asked again after a rule's date, per week: 0
Check: manual no command measures this signal yet, a person reads it
