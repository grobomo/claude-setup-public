# Run the Phase 6 exit checks and report on #1728
<!-- Index: Run the Phase 6 exit checks and report on #1728 || tests/live/phase6-exit.sh runs X1 to X5, one line each (#1856) -->

Step 10 of wiki/plans/rebuild-phase-6.md. Run it on the host after the retire (step 9). It is read only: it never starts or stops a unit.

1. `cd` to the clone and run `tests/live/phase6-exit.sh`.
2. Output: one line per check, `X<n> PASS|FAIL|SKIP detail`, then a summary. X1 board writers, X2 timer count (keep-marked and systemd, max 12), X3 no claude older than 35 min, X4 all scenarios, X5 hub-status page in the browser (SKIP when the machine is short of memory is allowed).
3. Exit 0: all passed. Exit 1: a check failed; the last line is `add manager label`. Add that label to #1728 by hand.
4. Paste the whole output as a comment on #1728 in a code block (38 columns: the long detail is cut at 120, so re-wrap or trim it).

Test without the host: `bash tests/live/phase6-exit-dry-run.sh` (fixture commands via `P6_AUDIT`, `P6_INVENTORY`, `P6_NOLONG`, `P6_SCENARIOS`, `P6_BROWSER`, `P6_SYSTEMCTL`). `P6_MAX_TIMERS` (12) and `P6_TIMER_GREP` (claude, which system timers count) tune X2.
