# Lesson: a dry run with no end date and no pass rule never goes live (#1197)

A dry run only helps if something wakes up when it ends and says what "good" means. Book the date at deploy time and file the check as a card for the agent that deploys, not the manager (#1175).

Check: `bash tests/test_dry_run_reminder.sh`.
