# Lesson: run a new periodic job inside an existing scheduler before adding a timer (#2536)
Topics: workers

- A keep-timer cap (X2, 12) makes every new timer cost; cleanups.timer already runs jobs per cadence as the right account, so a one-line job did the work of a service + timer + installer.
- `python3 -I` drops the script dir from sys.path: a sibling import (`import tick`) needs an explicit sys.path insert.
