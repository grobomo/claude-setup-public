# Prune the always-loaded rules (#260)
<!-- Index: Prune always-loaded rules || audit, sizes before/after, proposals (#260) -->

Why: every rule is read every turn and crowds the context (#207, habit 5). Measure, then cut what is duplicated, stale or enforced elsewhere.

Measure (bytes, `wc -c`):

```
file               before  after
repo CLAUDE.md       2481   1906
stop-message.txt      931    678
reddit SKILL.md.in   1496   1346
stop-rules (7)       3384   3384
global CLAUDE.md    10649  10649
```

Done here: repo CLAUDE.md (-23%); stop-message.txt (-27%, merged its items 2 and 3, which repeated global rule 3); reddit skill (-10%, shorter description, dropped a line the wrapper makes obvious). Part 2 of #260. Dropped the pinned kernel and version lines (they go stale; the check command is kept), the numbered source list (now one line), and wording repeated from the global rules.

Not done, needs the owner:
- stop-rules/ is a protected path (CODEOWNERS), so a worker cannot change it. Rules 02 and 06 repeat the "another Claude is working on it" exception; one shared sentence would save about 300 bytes.
- The global CLAUDE.md is the big cost. Its calibration log is about 6 KB of dated history. Proposal: keep the rules, move the log to a wiki page that is read on demand, and keep one line per active rule. Rule 3 (cite sources) is mirrored by the stop rules and hooks; rule 9 duplicates the awk check in the tests.

Rule of thumb: re-measure with the table above after each cut. A rule a test or hook already enforces can be one line.

Testing gotcha: the stop hook skips itself under `claude -p` (headless guard), so test_work_hooks.sh shows 26 false failures inside a worker run. Run it detached: `setsid -f bash -c 'bash tests/test_work_hooks.sh > /tmp/out 2>&1'`; all 96 pass.
