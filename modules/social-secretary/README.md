# social-secretary: core logic (#191)

Plan: [wiki/plans/social-secretary.md](../../wiki/plans/social-secretary.md). Part 1 is the pure logic; part 2 (#1125) is the phone page.

`friends.py` (Python 3, stdlib only) reads one Markdown file per friend from a notes repo and answers: who is due for a talk, which dates are close, search by name, add a note (and commit it), and what the summary call may see (only that friend's file).

## Parts
- `friends.py`: the logic.
- `summarize.py`: the summary call.
- `build-today-list.py`: the daily list.
- `serve-social-secretary.py`: the phone page.
- `tests/`: one test per Python file.

## First steps
1. Make a notes folder (the private repo in real use) with one file per friend, e.g. `ann-example.md`:
   ```
   name: Ann Example
   every_days: 14
   birthday: 03-15
   date: 06-01 Anniversary

   ## 2026-12-01
   Talked about their garden.
   ```
2. In Python: `import friends as F; fr = F.load_friends("notes"); F.today_list(fr, datetime.date.today())`.
3. Test: `python3 -I modules/social-secretary/tests/test_friends.py`

## Rules
- Friend id = file name without `.md`, only `a-z 0-9 -`. Anything else is refused (no path tricks).
- A note's text can never forge a heading or header: lines starting with `#` are indented.
- Real notes never go in this public repo; use made-up friends in examples.

## Phone page (#1125)
`serve-social-secretary.py`: Today list, search, add a note (type, or use the keyboard's mic). Every route needs a login (TOTP, same gate as the todo app, own cookie). Unlike the todo app the gate cannot be off: no `LOGIN_SECRET_FILE` = the server refuses to start. Only `/login` and `POST /api/login` answer without a session.
- Environment: `NOTES_DIR` (git repo of friend files), `LOGIN_SECRET_FILE`, `STATE_DIR`, `BIND` (default 127.0.0.1), `PORT` (default 8092), `LOGIN_COOKIE_SECURE=0` for plain http.
- A saved note is committed in the notes repo; the service user needs a git identity.
- Test: `python3 -I modules/social-secretary/tests/test_serve.py` (real server, fake code verifier).
- Not installed: creating the user or container, the notes repo and the service unit is a human step.

## Daily Today list (#1253)
`build-today-list.py` writes `STATE_DIR/today.json` (atomic). `/api/today` serves it when its `date` is today (`"source": "timer"`), else computes live (`"source": "live"`). Page only: no push or email.
- Job: clock user job `modules/clock/user-jobs.d/social-secretary-today` (#2597), daily 05:00 America/Chicago (within the 15-min tick). Env from `~/.config/social-secretary/env` (`NOTES_DIR`, `STATE_DIR`, same as the page).
- Test: `python3 -I modules/social-secretary/tests/test_build_today.py`

## Master log (#2981)
`build-today-list.py` writes `social-secretary.built` (level 1, only when the due list changed) and `social-secretary.failed` (level 2: bad setup or a build error) to `tools/master-log`. A quiet run writes nothing; a missing or failing writer changes nothing.

## Summary call (#1270)
`summarize.py`: one `claude -p --model haiku --tools ""` call per friend, fed only that friend's file. Cached by a hash of the file (a new note means a new call). Daily budget `SECRETARY_SUMMARY_BUDGET` (default 20); a call counts before it starts. The page route is `POST /api/summary` with `{"id": slug}`; it answers 429 when the budget is used. The notes go to the Claude API.
- Test: `python3 -I modules/social-secretary/tests/test_summarize.py`

## Not built yet
1. A button on the page that calls `/api/summary` (say on the page that the notes go to the Claude API).
