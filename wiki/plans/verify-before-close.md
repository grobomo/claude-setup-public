# Plan: verify before close; auto-close after 48 h (#167)
<!-- Index: Verify before close (#167) || never close early; auto-close after 48 h -->

Status: done 2026-12-11 (#167): `board qa-close`, 48 h / 24 h defaults, the Done guard (`--user-asked`), secretary step and session facts are on main (tools/board, run-secretary.sh, tests/test_board.sh).

Ask (user, #167, from #133): "I never close an issue myself; done work goes to Verify. If an issue sits in Verify for 48 hours with no reply, close it with the note 'closed due to no response after 48 hours'."

Today: `board verify N` starts a 24 h watch; when due, the session facts tell Claude to check and `board move N Done` (closes the issue). Nothing stops Claude closing early (#133).

## Steps (tests first)
1. `QA_HOURS` default 24 -> 48. `QA_NOTE_HOURS` 12 -> 24: one status note halfway, as now (the #83 plan kept notes rare).
2. New `board qa-close` (no AI): for each due watch row, read the card. Still in Verify = no reply (a user comment already moves a Verify card to Queued via `secretary collect` -> `board answered`). Then `gh issue close -c "closed due to no response after 48 hours"`, card -> Done, row dropped. Card elsewhere: row dropped only.
3. `run-secretary.sh` (secretary.timer, every few minutes, no AI) runs `board qa-close` after collect, so a reply that arrives in the same minute is seen first.
4. Guard: `board move N Done` refuses while the issue is open, unless `--user-asked` (the user said to close it). Closed issues (user closed it in the app) still sync to Done, so `board lint` fixes keep working.
5. Wording: session facts ("due: auto-closes; never move to Done yourself"), secretary review step 3 (STALE -> Verify, not close), `board --help`, wiki/plans/qa-watch.md.
6. Existing watches: add 24 h to each due time once (they were set at 24 h).
7. Mutants: drop the Verify check in qa-close; drop the guard; wrong note text.

## Undo
`QA_HOURS=24`, remove the qa-close line from run-secretary.sh; the guard is one `if`.
