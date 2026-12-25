# How to add a part to the master log (#2954)
<!-- Index: Add a part to the master log || steps, line format, test; every part must write lines (part of #1728) -->

Rule: every part writes master-log lines, and a new part is not done without them (plan: wiki/plans/master-log.md, "Logging rules"). A reflex fix (nerve plexus) writes a level 1 line; normal output with nothing happening stays out. Reading and tuning: [read-master-log.md](read-master-log.md).

## Steps

1. Pick a PART name (lower case letters, digits, `-`, `_`) and event kinds `PART.what` (`alarm.fired`, `disk.fixed`).
2. Call the writer at each change, failure or fix, not on every quiet tick:

```
tools/master-log add PART KIND \
  LEVEL SUBJECT "short text" [EV]
```

3. Never let the log break the script: ignore the exit code (`|| true`).
4. Levels: 1 = note (a fix, a recovery), 2 = warn, 3-4 only through a rules file `modules/pain/master-log-rules/PART.json` (see section 4 of read-master-log.md). No rules file (or no rule for the kind): capped at 1, so level 2 needs a rules file too; the daily guard.unruled line flags a level 2+ kind with no rule (#2992). The writer drops level 0, so a level-0 kind is written at level 1 and its rule drops it (lesson 2939).
5. Write the test (below) and register it in `tools/local-tests.d/PART-master-log-NNNN.conf`: one line per file the test covers, `FILE<TAB>bash tests/test_X.sh`.

## Line format

One JSON object per line: `ts`, `part`, `kind`, `level`, `subject`, `fp`, `msg` (cut at 200), `ev`, `seq`. The same `fp` inside 10 min is collapsed into one `repeat` line.

## Test

Point `MASTER_LOG_DIR` at a temp dir, run the part, read `master.jsonl`, and check:

- the event writes one line with the right part, kind and level;
- a quiet run writes no line;
- a missing or failing `tools/master-log` leaves the part working.

Model: tests/test_worker_alarm_master_log.sh. Then break it on purpose (remove the writer call) and see the test fail: `tools/run-mutation`.
