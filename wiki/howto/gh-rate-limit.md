# GitHub rate limits: backoff, shared cards copy, health check (#669)
<!-- Index: GitHub rate limits: backoff, shared cards copy, health check (#669) -->

GitHub has two limits. The quota (GraphQL 5000 points an hour) and the
secondary (abuse) limit, which answers a burst of calls with HTTP 403
"secondary rate limit" even when the quota is nearly full. On
2026-12-15 the second one stalled the router and the board sync.
Source: https://docs.github.com/en/rest/using-the-rest-api/rate-limits-for-the-rest-api#about-secondary-rate-limits
("wait at least one minute", honor `retry-after`).

What the tools do now:
- `tools/gh_limit.py` wraps gh for `tools/board`. Every call is logged
  (time, tool, first two gh words) to `~/.local/state/claude-setup/gh-limit/calls.tsv`.
  On a secondary-limit answer it writes "blocked until T" (every tool
  sees it), waits with jitter (the retry-after hint, else 60 s, doubling,
  at most 120 s), retries at most twice, then gives up. A tool that starts
  during a block longer than 120 s fails at once (rc 75) instead of adding to the storm.
- `board cards-json` (router, check-queued-cards, unblock-cards,
  dispatch-queued-cards) reuses one copy for 30 s (`BOARD_CARDS_TTL`, 0 = off).
  Any board command that changes a card drops it.
- `tools/gh-limit-check`: WARN (exit 1) when GraphQL remaining is under
  20% or a secondary hit was logged in the last hour. `--top` lists the
  top callers of the last 24 h (step 1 of the card).
- Test: `bash tests/test_gh_limit.sh` (fake gh, no sleeping).

## Log every gh call: the gh shim (#820)

`tools/gh-shim/gh` is a tiny `gh` placed first on PATH. It appends a row
(time, calling script, first two gh words) to the same calls.tsv, then
`exec`s the real gh: same args, stdin, stdout, stderr and exit code. So
every tool that runs `gh` is counted, with no change to the tool.
- Real gh: the next `gh` on PATH that is not the shim itself (realpath
  compare, so no self-loop), or `GH_REAL`. None found: exit 127.
- Caller: the script named in the parent's /proc cmdline (bash x.sh,
  python3 x.py); else the parent's program name.
- `gh_limit.run` already logs; it sets `GH_SHIM_SKIP=1` so a call is
  not counted twice.
- Where it is on PATH: wake-idle-claude.sh (claude-wake timer: router,
  secretary, merge sweep and everything they start), route-start (worker
  `claude -p`; the worker logs to its own home's state dir), and
  start-claude-work.sh (the interactive Claude session).
- Not covered: services that set `GH=%h/.local/bin/gh` (absolute path,
  e.g. sweep-needs-you, archive-done-cards, comms-app) and units that
  do not go through these three scripts. Add the shim dir to that
  unit's PATH and drop its GH line to count them.
- After a day: `tools/gh-limit-check --top` shows who calls most.
- Test: `bash tests/test_gh_shim.sh`.

Still open: move the heavy callers to `gh_limit.run` (retry/backoff),
and run `gh-limit-check` from the status block or a timer.

## Slow board reads (#792)

`BOARD_STALE_OK=1 board list ...` (set by the session start hook and the status-now check) waits at most `BOARD_STALE_WAIT` seconds (default 4) for a refresh; if it is slower it prints "(copy N min old)" and the last saved copy, and the refresh finishes in the background. A card-changing command keeps the copy but marks it stale.

## Who calls board (#819)

Each row of `calls.tsv` now also has the tool's subcommand (`list`, `cards-json`, `sync-now`, ...) and the parent program: the nearest ancestor process that is a real program, skipping wrappers (`timeout`, `env`, `flock`, ...) and inline shells (`bash -c`). A script run by an interpreter is named by the script (`python3 -I tools/route-cards-to-workers` -> `route-cards-to-workers`); a command typed by a Claude session shows as `claude`. The gh shim (#820) writes the same 5 columns: subcommand `-` (gh run directly, no tool subcommand) and the parent of the calling script. A call made through `gh_limit.run` is logged once: run() sets `GH_SHIM_SKIP=1` for its gh, so the shim does not add a second row (tests S11, S13 in `tests/test_gh_shim.sh`). Rows from before have 3 columns and still count in `--top`.

`tools/gh-limit-check --by-parent [MIN]` lists calls/min per caller, gh kind, subcommand and parent over the last MIN minutes (default 30), most first. Use it to find the caller to cut, then again after the fix with the same MIN to compare.

`board sync-now` (run by `tools/doing`, the secretary and the task-line hook) now reads the project once per run (it read it 2-3 times, plus once more in focus), and it only marks the shared copy stale when it wrote to the board. Every board write in sync-now is in `focus()` (`set_status`, `set_agent`, `clear_agent`, all `gh project item-edit` through `gh()`); `gh()` sets `WROTE` for any call that is not a known read, and sync-now marks the copy stale in a `finally` when `WROTE` is set, so a run that dies halfway after a write still marks it (test LC12). Before, every sync-now made the next `cards-json` or `list` reader fetch again even when nothing changed.

## Fewer redundant calls (#837)

- `board move` calls `gh issue close` / `reopen` only when the issue state differs from the target (the item already carries OPEN/CLOSED).
- `tools/unblock-cards` reads the comments of all blocked cards with one `gh issue list --label blocked` per tick (was one `issue view` per blocked card), and looks each blocker up once per run. Left alone: one `issue view` / `pr view` per distinct blocker.
- The unknown parent of about 3.6 unblock-cards calls/min: the only caller in the repo is `route-cards-to-workers` (its `unblock()` step), so the "?" is most likely that same router started in a way the parent walker cannot name. Not provable from the repo; after deploy, check `tools/gh-limit-check --by-parent 30` for any remaining `unblock-cards` row.

## REST core quota alarm and hourly report (#1581)

The REST core quota (5000/h) is shared by the manager, workers and timers on the one gh login; it ran out on 2026-12-19 13:54-14:03. The plain `tools/gh-limit-check` now also WARNs when core remaining is under 10% before its reset, and names the top caller of the last hour from calls.tsv. `tools/gh-limit-check --hourly [HOURS]` prints the top 3 callers per clock hour (default 24 h). The call log is cut by size (1 MB), not by age; on 2026-12-19 it held 87 h in 126 KB, so 2 days are kept. Gap: that is far fewer rows than a 5000/h burst, so most callers (workers, timers) do not run through the shim yet; the alarm then names only the logged ones. Test: `bash tests/test_gh_limit.sh` (GL23-GL26).

## A rate limit is a skip for periodic jobs (#3835, #3959)

A rate limit clears by itself, so a job that runs every tick skips the pass instead of failing ([lesson](../lessons/3835-rate-limit-is-a-skip.md)). Other errors still fail.
- Board follower (`modules/ingest/follow.py`, follow mode): gh exit 75 or "rate limit exceeded" prints "SKIP follow.py: rate limited, state file kept, next tick retries" and exits 0. Catchup and import still exit 1: they have no next tick. Test: `python3 -I tests/ingest/test_follow_rate_limit.py`.
- Needs-you sweep (`sweep-needs-you.py`): "rate limit" in a read error prints one `SKIP sweep-needs-you: rate limited: ...` line, writes no row, moves nothing, exits 0.

## Write guard: no writes from a temp HOME (#4080, RCA 0040)

Both the gh shim and `gh_limit.run` refuse a write (exit 78, one stderr line "gh guard: refused ...", one row in `gh-limit/guard.tsv`) when HOME, STATE_DIR or XDG_STATE_HOME is under /tmp, /var/tmp or $TMPDIR and the gh to run is not itself under one. A write is a write verb (`issue create`, `pr merge`, `project item-edit`, ...) or a `gh api` call that is not GET (a graphql call only for a mutation). A fake gh in the test's temp dir still runs, so hermetic tests keep working ([lesson](../lessons/4080-guard-keys-on-real-binary.md)). No env var turns it off: a test fakes gh instead. Test: `bash tests/test_gh_shim_write_guard.sh`.

## Pace per caller (#4586, RCA 0135)

The gh shim and `gh_limit.run` (first try only) take one token from the caller's own bucket (`gh-limit/pace/CALLER`, flock) before each call: `GH_LIMIT_CALLER_PER_MIN` tokens a minute (default 150; 0 = off), at most one minute saved. No token: the call sleeps until its token, or, when that is over `GH_LIMIT_MAX_SLEEP` (120 s), fails with rc 75 and "gh paced: CALLER is over N gh calls a minute ...". So one runaway caller waits alone and never writes the shared block ([lesson](../lessons/4586-pace-before-the-shared-limit.md)). Each paced call adds a `paced` row to `gh-limit/hits.tsv`; `gh-limit-check --top` marks that caller "paced N", and the hit WARN does not count paced rows. Test: `bash tests/test_gh_limit_pacing.sh`.

## Primary hit with nothing spent (#4577)

After a primary-limit answer the tool reads `gh api rate_limit` and blocks each resource at 0 until its reset (#3560). When none shows as spent, only GraphQL is blocked, for `GH_LIMIT_UNSEEN_S` (900 s); REST keeps running (before, the shared block stopped everything). hits.tsv rows now end in `primary` or `secondary`, and the hit WARN counts each kind ([RCA](../rca/graphql-unseen-hit-blocks-rest.md)). Test: `bash tests/test_gh_limit.sh`.
