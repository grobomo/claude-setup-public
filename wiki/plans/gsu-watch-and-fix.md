# Plan: watch gsu runs, offer a fix (#97)
<!-- Index: Watch gsu runs, offer a fix || built, #97 -->

Status: done 2026-12-09 (steps 1-4 built; watch-gsu-runs.py live). Card: #97.

## Goal
Claude follows a gsu run live and offers a fix for a failed step
at once, not hours later (round 2 of #8 failed at step 5, exit
127, and was found only when the user asked).

## Already done
1. Live read: gsu v6 gives run logs to Claude's group, read-only
   (wiki/plans/gsu-v6.md, modules/claude/gsu-run/README.md).
2. Failure alert: `watch-gsu-runs.py` (user timer, every minute)
   queues a failed or STOPPED run to the secretary, once per run.

## Still to do
3. Session start: show-session-facts.sh prints a line per gsu run
   in progress: run.log without audit.md, changed in the last 6 h
   (a crashed run never writes audit.md). Failed runs are already
   queued by step 2. Tests G1-G3 in tests/test_work_hooks.sh.
   Done 2026-12-09.
4. Fix flow (no new code in gsu): the step-2 alert already tells
   Claude to write the next round's sudo plan, post it on the
   issue, ask for a new yes, and never run it. Only a new "yes"
   lets the user start gsu with it (#97: "Never auto"). Named in
   modules/claude/gsu-run/README.md. Done 2026-12-09.

## Not doing (and why)
- gsu waiting for a fix before it closes: the window would stay
  open longer, so it would hold root longer. A new short run is
  safer and needs the yes anyway.
- Auto-run of a fix: forbidden (security boundary).

## Checks
- Step 3: test file in modules/claude/continuous-work/tests.
- Break test: remove the new line's code, test must fail.
