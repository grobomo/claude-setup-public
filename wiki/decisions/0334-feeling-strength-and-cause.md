# Decision 0334: feeling records get a strength 0-5 and an optional cause word
Topics: workers
<!-- Index: Feeling strength and cause (#4707) || amends 0313: strength 0-5, closed cause list, change over time -->

Status: accepted (#4707, dl-1842f3a0, part of #1728). Amends decision 0313 (its body is unchanged).

## Context
The user asked on #4446 (item 9610) whether pain/pleasure should become emotions, a scale or a vector. The manager decided in a #4446 comment (the sources are there: the decision rests on the manager's reading, no new search was made in this run).

## Options
1. Keep the three labels only: too coarse to show a case getting better or worse.
2. Free-form emotion names, arousal or vector fields: the model invents names, so records cannot be compared or counted.
3. Keep the label, add strength 0-5 (integer) and an optional cause word from a closed list.

## Choice
Option 3. Each record keeps `score` (pain, neutral, pleasure) and adds `strength` (integer 0-5) and `cause` (one word from tools/feeling-causes.conf, or empty). Start list: frustrated, confused, blocked, pleased, relieved. A reply with strength outside 0-5 is refused (no record, retried next run); a cause not on the list is dropped and the record kept. No free-form names, no arousal or vector.
Rollups (tools/rollup-user-sentiment) show change over time: per card (first and last signed value, pain negative, pleasure positive) and per day (counts and signed sum). There is no single overall average.

## Why
A closed list and a small integer keep records comparable and cheap to check; the change per card is what the reflections need. Old records have no strength and count as 0 in the signed value.

## Limits
Same as 0313: scores feed reports and ordering only, never close or hide a case (decision 0212). Files: tools/score-user-messages, tools/rollup-user-sentiment, tools/feeling-causes.conf, tests/test_score_user_messages.py.
