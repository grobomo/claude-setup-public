# Lesson: a loader that steers every worker must fail open and expose one interface (#1242)

- A bad runbook must never crash the router: catch the parse error, log one line, return "no process". Test it with a bad file and a binary file.
- A label becomes a file name, so allow only `[a-z0-9-]` names; otherwise `../x` reads outside the folder.
- Give later cards two functions (`process_for`, `process_rules`) so they never touch the parser.
- Gotcha: the level-name test rejects the old level word in test names.
