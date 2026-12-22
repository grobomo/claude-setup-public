## Plan
Card: the live run must want the RCA count from tests/pain/rca-signals.json, not 32. Design: when PAIN_SCENARIOS_WANT is unset, count "rcas" keys with python3 -I; unreadable catalog exits 2 with a message (no fallback number). New env PAIN_RCA_SIGNALS (catalog path) lets the test use a temp catalog. Header and wiki/howto page no longer name 32. Source: #2037, #1728.

## Tests
Test: 3 RCAs + 3 dirs passes, 4 RCAs fails on count, missing catalog exits 2; all ok.
Mutation: fixed `want=32` back: 3 cases fail (3-RCA, unreadable, all-ok).

Lesson: wiki/lessons/2037-want-from-catalog.md

## git diff --stat

```
 tests/live/run-pain-scenarios-worker.sh | 15 +++++++++++----
 tests/test_run_pain_scenarios_worker.sh | 10 ++++++++++
 wiki/howto/run-pain-scenarios.md        |  8 ++++----
 wiki/lessons/2037-want-from-catalog.md  |  3 +++
 4 files changed, 28 insertions(+), 8 deletions(-)
```

## How to test
1. Open card #2037 in the app and read the merge note.

Tap ok if it works, problem if not.

