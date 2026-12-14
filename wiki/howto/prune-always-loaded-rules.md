# Prune the always-loaded rules (#260)

Why: every rule is read every turn and crowds the context (#207, habit 5). Measure, then cut what is duplicated, stale or enforced elsewhere.

Measure (bytes, `wc -c`):

```
file               before  after
repo CLAUDE.md       2481   1906
stop-message.txt      931    931
stop-rules (7)       3384   3384
global CLAUDE.md    10649  10649
```

Done here: repo CLAUDE.md only (-23%). Dropped the pinned kernel and version lines (they go stale; the check command is kept), the numbered source list (now one line), and wording repeated from the global rules.

Not done, needs the owner:
- stop-rules/ is a protected path (CODEOWNERS), so a worker cannot change it. Rules 02 and 06 repeat the "another Claude is working on it" exception; one shared sentence would save about 300 bytes.
- The global CLAUDE.md is the big cost. Its calibration log is about 6 KB of dated history. Proposal: keep the rules, move the log to a wiki page that is read on demand, and keep one line per active rule. Rule 3 (cite sources) is mirrored by the stop rules and hooks; rule 9 duplicates the awk check in the tests.
- stop-message.txt items 2 and 3 overlap global rule 3; shorten after the global cut.

Rule of thumb: re-measure with the table above after each cut. A rule a test or hook already enforces can be one line.
