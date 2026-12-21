# Lesson: to give a sandboxed agent fresh data, let the trusted service that already reads it write files into the agent's folder, not a new token (#1642)
Topics: comms-app security

The receptionist has only Read/Grep/Glob in its own folder (decision 0033). It could not find a card filed minutes earlier: its board list was up to 10 minutes old. The user asked for an API server with limited GitHub access for it.

The comms app already reads every issue it shows or creates. Now it also writes `cases/N.md` (title, column, labels, body, last 10 comments, fetch time) into the receptionist folder at that moment. Zero new credentials, zero network for the agent, and the data is as fresh as the app's last read.

Gotchas:
- Wrap all GitHub text with `agent_firewall.wrap` (random-token envelope), so a body with a fake closing tag cannot end the data early.
- Write to a temp file and `os.replace` it: the agent may read mid-write.
- Cap the folder (200 files, oldest by mtime out), or it grows forever.

Check: `bash tests/test_comms_reception_cases.sh`.
