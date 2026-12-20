# How to: scheduled manager reminder cards
<!-- Index: How to: scheduled manager reminder cards || B8 of the pipeline rebuild: a timer files a manager card on a schedule (#1678) -->

Purpose: the manager checks the flow log on a schedule even when no alarm fires (B8 of wiki/plans/pipeline-rebuild-1420.md, #1678).

## Config

`config/manager-reminders.conf`, one reminder per line, TAB-separated: `NAME`, `SCHEDULE`, `CHECKLIST` (a file under `config/manager-reminders/`, path from the repo root).

- `every 4h :17`: every 4 hours (N must divide 24; UTC hours 0, 4, 8, ...) at minute 17.
- `daily 08:17 CST`: once a day; zone is CST, CDT, UTC or an IANA name.
- Minutes 0 and 30 are refused (off-the-hour rule).

## Rules the tool keeps

- A due time files one card via `tools/board add Queued ... --label manager` (a plain caller; tools/board is not changed).
- The previous card of that name still open: nothing is filed (no pile-up). That slot is skipped, not queued: the next slot after the close files.
- After a restart or reboot only the latest missed due time counts: one card, not one per slot. A new reminder files once at its first tick.
- The body is the checklist plus the latest row of flow.jsonl.
- Every filing, skip and error is a line in `~/.local/state/claude-setup/manager-reminders.log`. State: `manager-reminders.json` in the same folder.

## Install (user units, no sudo)

    U=~/.config/systemd/user
    cp modules/system/manager-reminders.* \
      $U/
    systemctl --user daemon-reload
    systemctl --user enable --now \
      manager-reminders.timer

The unit expects the checkout at `~/claude-setup`. The timer ticks every 10 minutes at minute 7, 17, ... ; a tick that is not due does nothing. Check: `tools/file-manager-reminders` by hand, then the log.

Test: `bash tests/test_manager_reminders.sh` (fixture clock, fake board).
