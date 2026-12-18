# Lesson: read the real writer before matching its file names (#1236)

The agents view (#1220) matched only `DATE-HHMMSS.json` journals, read an inbox key no agent set, and a `cards_filed` key no writer wrote. Its tests used the same made-up names, so they passed while every real agent would show "no data".

- Before parsing another program's files, grep the writer (here run-role-agent.py, file-role-cards.py, trigger-role-agent.py, run-alarm-agent.py) for the path and record shape.
- Build test fixtures from those shapes, and add one test that checks the real config (AGENTS) points at sources that exist in some writer.
- When two name forms can exist (`DATE.json`, `DATE-HHMMSS.json`), pick the newest by mtime: by name `-` sorts before `.`, so the date-only file looks newest.
