# Run the Phase 6 exit checks and report on #1728
<!-- Index: Run the Phase 6 exit checks and report on #1728 || tests/live/phase6-exit.sh runs X1 to X5, one line each (#1856) -->

Step 10 of wiki/plans/rebuild-phase-6.md. Run it on the host after the retire (step 9). It is read only: it never starts or stops a unit.

1. `cd` to the clone and run `tests/live/phase6-exit.sh`.
2. Output: one line per check, `X<n> PASS|FAIL|SKIP detail`, then a summary. X1 board writers, X2 timer count (keep-marked and systemd, max 12), X3 no claude older than 35 min, X4 all scenarios, X5 hub-status page in the browser (SKIP when the machine is short of memory is allowed).
3. Exit 0: all passed. Exit 1: a check failed; the last line is `add manager label`. Add that label to #1728 by hand.
4. Paste the whole output as a comment on #1728 in a code block (38 columns: the long detail is cut at 120, so re-wrap or trim it).

Test without the host: `bash tests/live/phase6-exit-dry-run.sh` (fixture commands via `P6_AUDIT`, `P6_INVENTORY`, `P6_NOLONG`, `P6_SCENARIOS`, `P6_BROWSER`, `P6_SYSTEMCTL`). `P6_MAX_TIMERS` (12) and `P6_TIMER_GREP` (claude, which system timers count) tune X2.

## Run 2026-12-22

Run by a worker (claude2) from a clone of main, #2242. Read only.

Dry run, `bash tests/live/phase6-exit-dry-run.sh` (fixtures; it prints no X lines, only its verdict):

```
phase6-exit-dry-run: ok
exit 0
```

Live run, `tests/live/phase6-exit.sh` (detail trimmed to 38 columns):

```
X1 FAIL exit 1
  tools/approval-queue:982
  rogue column: move ... "Queued"
X2 FAIL systemctl failed
  (user 1, system 0)
X3 FAIL exit 1 pid=5690 age=685m
X4 PASS 80 scenarios: 80 pass,
  0 fail, 0 skip
X5 SKIP browser check skipped:
  node cannot exec in image
  claude-browser here (#694)
phase6-exit: 3 of 5 checks FAILED
add manager label
exit 1
```

Results: X1 FAIL, X2 FAIL, X3 FAIL, X4 PASS, X5 SKIP (allowed).

### Gaps found

- X1 (owner: manager): the board-writer audit flags `tools/approval-queue` line 982, a move to column "Queued" that is not in the allowed column list. Fix the call or allow the column.
- X2 (owner: manager, fix #2246): with no user bus the check now retries `systemctl --user` with `XDG_RUNTIME_DIR=/run/user/UID`. If that still fails, X2 reports `FAIL no user bus: run from the manager session`, never PASS without a count. The dry run covers both paths (`bash tests/live/phase6-exit-dry-run.sh` prints `phase6-exit-dry-run: ok`). The real count still needs one run from the manager session.
- X3 (owner: manager): a claude process (pid 5690) was 685 min old, over the 35 min limit. Find which session it is and stop or exempt it.
- X5 (owner: manager): SKIP is allowed, but the browser image cannot run node for this account (#694), so the hub-status page was not checked.
