# social-secretary: core logic (#191)

Plan: [wiki/plans/social-secretary.md](../../wiki/plans/social-secretary.md). This is part 1: the pure logic, no service yet.

`friends.py` (Python 3, stdlib only) reads one Markdown file per friend from a notes repo and answers: who is due for a talk, which dates are close, search by name, add a note (and commit it), and what the summary call may see (only that friend's file).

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

## Not built yet (split into next PRs)
1. Phone page behind the VPN with its own login (reuse `modules/comms-app/login_gate.py`).
2. Daily user timer that writes the "Today" list.
3. Claude summary and topics call (the user's account pays; say so on the page).
