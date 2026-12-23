# config/

Tracked settings that hold no secret and no real host name.

- `manager-reminders.conf`: one line per manager reminder, tab separated: NAME, SCHEDULE, CHECKLIST path. How to add one: wiki/howto/manager-reminders.md.
- `manager-reminders/daily-pr-audit.md`: checklist of the daily PR audit reminder (old PRs, PRs sent back often).
- `manager-reminders/flow-log-review.md`: checklist of the 4-hourly flow log review reminder (merge rate, error ticks).

To change a reminder, edit its checklist file; to add one, add a line to the .conf and a new checklist file (then name it here: tests/test_readmes_name_their_parts.sh checks).
