# claude/usage

See and limit Claude Code usage (#72). Plan: wiki/plans/claude-usage.md.

- `show-claude-statusline.py`: status line `Opus 5.5 | 5h 2% | week 86% | high`
  (last part: the effort level, only when Claude Code sends `effort.level`, #2773);
  then ` | P0 KEY` (the open P0 support key) or ` | P0 none` while a P0 signal is over its threshold, from `../continuous-work/p0-support.py --key`; nothing when calm (#4497);
  logs the limits (rate_limits from Claude Code, subscribers only) to
  ~/.local/state/claude-setup/usage-limits.csv, max every 10 min.
- `report-claude-usage.py`: hourly; tokens per day from the session
  logs + weekly % -> usage.md and usage-chart.svg in the PRIVATE
  wiki (~/claude-setup-private/wiki), not the live git tree, so
  deploy-main never sees local edits (#391); one GitHub
  comment when the weekly % passes 50, 75, 90 (once per week window).
  Also hand-overs per day (#78) from the secretary queue
  (SECRETARY_DB, default ~/.local/state/claude-setup/secretary.db):
  count, median wait, median k tokens per hand-over.
- `set-claude-token-saving-env.sh`: sets env keys in settings.json
  that cut tokens per reply: compact window 120k (decision
  wiki/decisions/0036-compact-window-120k.md). FORCE=1 replaces a
  different value.
- `install-claude-usage-report.sh`: turns on the hourly
  `claude-usage-report` job in the shared weekly-report.timer
  (../weekly-report, #1948) and removes the old own timer
  (first-time steps below).
- `install-claude-statusline.sh`: sets `statusLine` in
  ~/.claude/settings.json to `show-claude-statusline.py` (backup
  settings.json.bak-statusline).
- `tests/`: fakes only, no network (CI).

`tools/usage-pace` (repo root, #783) reads the newest CSV row and
  prints `ok|lean|triage weekly=N% elapsed=M%`; the start and Stop
  hooks and the daily reflection follow it (decision
  wiki/decisions/0083-weekly-usage-pacing.md). Nothing to install.

## First-time steps

    U=install-claude-usage-report.sh
    sh $U OWNER/REPO#ISSUE
    sh set-claude-token-saving-env.sh

Undo: `sh ../weekly-report/install-weekly-report.sh --off claude-usage-report`;
remove `statusLine` from ~/.claude/settings.json (backup:
settings.json.bak-statusline); remove
`CLAUDE_CODE_AUTO_COMPACT_WINDOW` from `env` (backup:
settings.json.bak-token-env).

Tests: `tests/*.sh` (fakes only, no network; CI).

Blocked session (#795): the status line stops while Claude is blocked by
the usage limit. The wake check (continuous-work/start-claude-work.sh)
then reads the work pane and appends `epoch,100,,` (session/5h) or
`epoch,,100,` (weekly) when it shows "You've hit your ... limit".
