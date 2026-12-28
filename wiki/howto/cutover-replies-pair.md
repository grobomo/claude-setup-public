# How to shadow and cut over the replies pair (#2149)
<!-- Index: Cut over the replies pair, day by day || shadow, flip, clean check, rollback; no root needed (#2149) -->

Source: [rebuild-phase-5](../plans/rebuild-phase-5.md) "Pair 1", [move-a-role-pair](move-a-role-pair.md) (the general rules), part of #1728. This page is the exact command list for the first pair, replies and reports.

## Does it need root? No.
The switch is one flat file, `$STATE/cutover/replies`, in the manager account's own state directory (mode 0700, owned by that account). `tools/cutover` writes it as that account, so there is no gsu steps file. Run every command below as the manager account, in the repo root. `$STATE` must be the same value the secretary and the wake script use; check it first:

```
echo $STATE
tools/cutover get replies
```

Check: `get` prints `old`, `shadow`, `new` or `retired`. Undo: nothing to undo (read only).

Optional: set `CUTOVER_HUB_SOCKET` to the hub socket so each flip is journaled. Without it the flip still works and the entry goes to `$STATE/cutover/spool.jsonl` (the command prints `(spool)`).

Every flip is a live change: add a row to the private server changelog and post the time on #1728.

## Before day 1: is it ready?
```
tools/phase5-ready replies
```

Check: every line says `ok`. A `missing` line is a stop: do not flip. Seen in a dry run without a hub: `missing hub-socket`, `missing unit clock.timer`, `missing clock-mirror`. Undo: nothing (read only).

## Before day 1: install the runner units
A manager step: a gsu steps file installs the runner units (LZ of #1728). Not written here. Then check:

```
tools/phase5-ready replies
```

Check: the output has `ok unit runner.timer`. Without it, `missing unit runner.timer` is a stop. Undo: nothing (read only).

## Before day 1: install the two user timers
Two clock jobs feed day 1: `phase5-shadow-tick` and `phase5-export-events` in modules/clock/user-jobs-fast.d (#2641). Nothing to install; they run once the cleanups clock runs. Check from the repo root:

```
systemctl --user list-timers \
  cleanups.timer
```

`phase5-shadow-tick.timer` runs the shadow draft writer. `phase5-export-events.timer` writes the events file `$STATE/phase5-events.jsonl` (the default for `tools/phase5-measure`; no `--events` needed). The event names it carries are `msg_in`, `reply_sent`, `user_wait`, `user_done`, `switch_flip`, `break_glass`.

Check: cleanups.timer has a NEXT time. Undo: `tools/cutover replies old` stops the tick; the export only reads.

Without both, day 1 has nothing to compare and the gate cannot pass.

## Day 1: shadow
Flip:

```
tools/cutover replies shadow
tools/cutover get replies
```

Check: `get` prints `shadow`. The old path is unchanged: `tools/secretary next` still gives items to the manager. The new part writes drafts to the shadow outbox only, never to GitHub.
Undo: `tools/cutover replies old`.

Read the report after at least 24 h and 20 compared items:

```
tools/shadow-report replies \
  --journal FILE
```

FILE is the JSON from `GET /journal?task=shadow-replies` (see [use-the-hub-api](use-the-hub-api.md)). Dry-run output (25 match, 1 differs):

```
shadow replies: 26 items
  match    25
  extra    0
  differs  1
  missing  0
  invalid  0
  unsafe   0
gate: PASS
  differs i99
```

Check: `gate: PASS` and exit 0. Any `unsafe`, `missing` or `invalid` is a stop; fix and let shadow run again. Post the report on #1728; the manager's read of it is the human gate. Undo: nothing (read only).

## Day 2: cut over (live)
Only after the gate passed and the manager read the report.

```
tools/phase5-ready replies
tools/cutover replies new
tools/cutover get replies
tools/secretary next
```

Check: `get` prints `new`; `secretary next` prints `nothing waiting (replies switch is new: the hub handles replies, #1865)`. The old wake and report timers log "cut over" and exit 0 on their next pass (1 to 2 min). Then run the canary: one comment on the private test issue, a reply before its deadline ([run-the-canary](run-the-canary.md)).
Undo: the rollback below.

## Days 2 to 4: the clean check
Once a day:

```
tools/phase5-measure --clean replies
```

It reads `$STATE/phase5-events.jsonl`, written by `phase5-export-events.timer`.

Dry-run output with one break-glass use on day 2 (T1 to T3 stand for epoch seconds; the real line has `dirty - break-glass use` on one line):

```
day 1 (start T1): clean
day 2 (start T2): dirty
  - break-glass use
day 3 (start T3): clean
replies: 1 clean in a row, not done
```

Check: exit 0 and `DONE` after 3 clean days in a row; exit 1 means not done (a dirty day resets the count; say it on #1728). With no flip to `new` in the events it prints `replies: no complete day since cut-over`. Undo: nothing (read only).

The same tool checks the day-11 targets: `tools/phase5-measure --targets` (reply p95 under 1800 s, "too few samples" under 20).

Do not delete old parts during these days. After `DONE`, the delete PR (plan step 9) removes them and writes `retired`.

## Rollback (back to old)
Use it for a wrong post, a stuck queue or a double reply.

```
tools/cutover replies old
tools/cutover get replies
tools/secretary next
```

Check: `get` prints `old`; `secretary next` gives the item that arrived while the switch was `new` (the queue keeps every item until `secretary done`). The old timers act within 1 to 2 minutes on their own timers (decision 0247: no wait for the slow clock lane). The flip makes that day dirty: the clean count restarts. Write a changelog row and the reason on #1728.
Undo of the rollback: fix the new part, shadow again, pass the gate, then `tools/cutover replies new`.

If the word is `retired` the old code is gone: fix forward, or restore the files from git history in a PR.

## What was run for this page
Every command above was run against a temporary state dir (`STATE` and `CUTOVER_STATE` set to a new temp directory) with fake journal and event files. The switch was never set in the real state dir.
