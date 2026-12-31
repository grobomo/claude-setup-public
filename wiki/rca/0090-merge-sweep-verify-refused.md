# RCA: merge-sweep verify refused by the chat-item gate (#4298)
<!-- Index: RCA: merge-sweep verify refused by chat gate || #4298, part of #1728 -->
Topics: board-and-github

## Symptom
Merged PRs 3784, 3780 and 3786 left cards #4213, #4210 and #4214 out of Verify (2026-12-29, 22:51-23:06 CST). Each logged "secretary say refused the test steps ... chat item 9035 is tagged new" and raised an alert item.

## Cause chain
1. `board verify` posts the test steps through `secretary say` with the default speaker.
2. The #4148 gate (`say`, `auto_check`) checks every default-speaker say while a chat item tagged new is given.
3. The merge-sweep runs as the manager account, so its posts looked like manager replies.
4. The #4148 tests covered only manager says, not router posts.

## Fix
`say` skips the chat-item gate (and the pin-word check) when `SECRETARY_SPEAKER=router`. `Sweep.verify` in tools/route-merge-green-prs sets it around the board call. tools/board is untouched (card #4271 changes it). A manager say keeps the gate. Test: tests/test_secretary_verify_skips_chat_gate.sh.

## Update 2026-12-30: tools/post-p0-card-events (#4456, dl-2555282d)
Same class of bug in another machine poster. Whys, checked in code:
1. tools/post-p0-card-events called `secretary say #N TEXT` with the default speaker, so the #4148 chat-item gate and the pin-word check (tools/secretary, `if auto_check:`) and the claim gate applied to fixed machine text.
2. A gate refusal exits 2 (tools/claim_gate.py `require`: SystemExit(2)); the poster treated every non-zero exit as "retry", so a refused note was sent again every run, forever.
3. tests/test_machine_posters_voice.sh listed only three posters; this one was not in it, so nothing caught the missing voice.

Fix: posts use `--as "L4 service"` (gate-exempt, #1607). Exit 2 writes one row to STATE_DIR/p0-card-events-dead.jsonl and the event counts as seen; other failures (a locked secretary DB raises sqlite3.OperationalError, exit 1) retry at most 3 times, then dead-letter. More than 3 due notes go as one note. The poster is now in the voice test.
