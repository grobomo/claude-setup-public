# How to retire the old system (Phase 6, manager steps) (#1857)
<!-- Index: Retire the old system: manager steps || the 7 live steps of Phase 6 with command, check, undo, who runs it; part of #1728 -->
Topics: board-and-github workers

Source: section "Needs the manager" of [rebuild-phase-6](../plans/rebuild-phase-6.md) (#1813), part of #1728. Siblings: [move a role pair](move-a-role-pair.md) (same switch and clean days), [manager jobs and owners](manager-jobs-owners.md) (#1830), [board field owners](board-field-owners.md) (#1821).

Do the steps in order. Each has the command, the check, the undo. Every live step gets a row in the private server changelog (`tools/log-server-change`, [log a server change](log-server-changes.md)) when it is done.

## One batch instead (#2148)

Steps 3, 4, 5 (hook part) and 6 are also one gsu batch: [wiki/queue/2148.steps](../queue/2148.steps) pins `modules/cutover/retire-old-system.sh` and its inputs into `/opt/claude-setup`, then runs it with `--dry-run` and for real. The script refuses (exit 1, nothing changed) unless `tools/cutover get board` prints `new` and `tools/phase5-measure --clean builds` (Phase 5's last pair) shows 3 clean days. It prints one line per unit, is idempotent, and `--undo` re-enables only what it disabled and restores the settings backup. Ending the manager session (step 5.2) stays a hand step. The timer list is `modules/cutover/retire-timers.txt`; a test keeps it equal to `tools/inventory-timers --plan`. The batch is not run by the card that built it: the manager approves it after steps 1 and 2 and the clean days. Check the result with [tests/live/phase6-exit.sh](../../tests/live/phase6-exit.sh) (X1 to X5). The manual steps below stay the reference and the undo.

## Who runs it, and gsu

All seven steps run as the service user that owns the manager session and its user units (`systemctl --user`, its `~/.claude/settings.json`, its state dir). None of them writes a root path, so none needs root by itself. A gsu run (with a sudo plan, see [gsu approval queue](approval-queue-gsu.md)) is needed only when you are not logged in as that user: then wrap the step in the plan as `gsu-ask runuser -l USER -c 'COMMAND'`, one plan per step, and check the result in the run log. Steps 3, 4 and 6 also run from a worker card (they only touch user units).

Lines in the blocks are at most 38 columns. `STATE` is the state dir of the manager account (default `~/.local/state/claude`).

## Tools this page uses

| Tool | State on main |
|---|---|
| `tools/cutover` | built (#1799) |
| `tools/shadow-report` (pair `board`) | built (#1800); the board data is not fed yet, see step 1 |
| `tools/audit-board-writers` | built (#1822) |
| `tools/inventory-timers` | built (#1828) |
| `tools/check-no-long-claude` | built (#1848) |
| BREAK_GLASS guard in `tools/board`, `tools/doing` | built (#1835) |
| task-line and flag-file no-ops (plan step 7a) | NOT built: no card yet |
| `modules/sync` runner that feeds the board shadow | NOT built: no card yet |

A step that needs a part marked NOT built says "after" and the part. Until then do not run it.

## Step 0: before anything (read only)

```
tools/audit-board-writers
tools/check-no-long-claude; echo $?
tools/inventory-timers --strict
```

Check: the audit prints no `rogue` line (exit 0), the long-claude check exits 1 only while the manager session lives, and every timer is marked (exit 0). Fix a failure first. Undo: nothing changed.

## Step 1: switch the board writer

After: the sync runner feeds the board shadow (not built, no card yet). Gate: the shadow gate of [move a role pair](move-a-role-pair.md) passes.

```
tools/cutover board shadow
tools/shadow-report board \
  --journal FILE
tools/cutover board new
```

`FILE` is the JSON of `GET /journal?task=shadow-board` from the hub (a saved copy). Run the report until it says `gate: PASS` and every `differs`, `extra` and `missing` line is read. Then flip to `new`.

Check, after the first tick on `new`:

```
tools/cutover get board
tail -3 $STATE/cutover/guard.log
```

The first prints `new`. The log shows `skipped` for a column or label write by `tools/board` or `tools/doing`, and the board still moves (sync did it). A `break-glass` line means someone used `BREAK_GLASS=1`: the day is dirty.

Undo, one tick:

```
tools/cutover board old
```

Then say it on #1728 with the time. After that, clean days count as in [move a role pair](move-a-role-pair.md).

## Step 2: deploy-main installs the no-ops

After: plan step 7a (task-line and flag-file no-ops) is merged. Not built yet; do nothing until its card is merged.

deploy-main does it by itself on its next run (see [deploy main](deploy-main-timer.md)). Check:

```
S=~/.local/state/claude-setup
grep deployed $S/deploy-main.log \
  | tail -2
find $S/status -mmin -10
```

The first shows the merge commit. The second prints nothing: the task-line files stopped changing. Undo: `tools/cutover board old` (the no-ops follow the switch), or revert the PR and let deploy-main run.

## Step 3: wake timer, only if still present

Phase 5 step 17 deletes it. Look first:

```
systemctl --user list-unit-files \
  'claude-wake*'
```

If it lists the timer:

```
systemctl --user disable --now \
  claude-wake.timer
```

Check: `systemctl --user is-enabled claude-wake.timer` prints `disabled`, and `list-timers` no longer shows it. Undo:

```
systemctl --user enable --now \
  claude-wake.timer
```

## Step 4: route-now timer, only if still present

Same, for the router timer.

```
systemctl --user list-unit-files \
  'claude-route-now*'
systemctl --user disable --now \
  claude-route-now.timer
```

Check: `is-enabled` prints `disabled`; new cards still reach a worker (the dispatcher does it). Undo:

```
systemctl --user enable --now \
  claude-route-now.timer
```

## Step 5: stop the manager session and its Stop hook

Only after the table in [manager jobs and owners](manager-jobs-owners.md) is confirmed on #1728: a job with no owner blocks this step.

1. Take the hook out of the settings. Save as a script and run it as the service user (it keeps a backup):

```
#!/bin/bash
p=~/.claude/settings.json
cp "$p" "$p.bak-retire"
python3 -I - "$p" <<'PY'
import json, sys
p = sys.argv[1]
d = json.load(open(p))
k = "keep-working-on-stop"
s = d["hooks"]["Stop"]
d["hooks"]["Stop"] = [
    g for g in s
    if k not in json.dumps(g)]
json.dump(d, open(p, "w"), indent=2)
PY
```

2. End the session (type `/exit` in it, or stop its tmux window).
3. Check:

```
grep -c keep-working-on-stop \
  ~/.claude/settings.json
tools/check-no-long-claude
echo $?
```

The count is 0 and the check prints nothing and exits 0. Run the check again after the next deploy-main run: the installer `install-continuous-work.sh` adds the hook back whenever it runs. If the count is not 0 again, do not re-run the installer until step 9 removes the hook line from it.

Undo: restore the backup and start a session by hand (break-glass, logged, the day is dirty):

```
C=~/.claude/settings.json
cp $C.bak-retire $C
```

## Step 6: fold the timers

```
tools/inventory-timers --plan
```

It only prints one `systemctl --user disable --now NAME` line for each timer marked `fold` or `retire` in `wiki/inventory/timers.tsv`. Read the list against the keep set in the plan (about 10), then run the lines you accept, one at a time, or save the output to a file and run it with `bash FILE`. A folded job must already run from its new timer (plan step 6b); do not disable a "fold" timer before that PR is merged.

Check:

```
tools/inventory-timers --count
systemctl --user list-timers | wc -l
```

The first prints the number of keep timers (about 10, at most 12). The second is that number plus 3 header and footer lines.

Undo, per timer: `systemctl --user enable --now NAME`, with NAME from the plan line.

## Step 7: delete after 3 clean days

Needs: 3 clean days in a row with the board `new` and 0 `rogue` writes (the audit and the board follower). A dirty day starts the count again.

1. Merge the delete PR (plan step 9; it needs a card, not filed yet).
2. deploy-main runs it. Check:

```
tools/audit-board-writers
tools/inventory-timers --count
systemctl --user list-timers | wc -l
```

The audit is clean, the count is about 10 and the list matches (plus 3 lines).

Undo: a delete cannot come back within one tick. Revert the PR and let deploy-main run; then re-enable the units from step 6. This is why nothing is deleted before the clean days.

## After the steps

The exit report (plan step 10) runs X1 to X5 on the host. Until the delete PR is merged, break-glass (`BREAK_GLASS=1`, a hand-started session) stays and each use is logged.
