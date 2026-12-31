# RCA: the user-key card filer checked titles only (#4514)
<!-- Index: RCA: user-key filer title-only dedupe || fixed in #4514, part of #1728 -->

Found: 2026-12-31, planner draft dl-1f5ea3f8. Part of #1728. Follows RCA user-key-filer-blind (#4488).

## Symptom
The filer skipped a key only when a card title, a main commit, a feed row or CLAIMS.carded named it (p0_step.py cardless_user_keys). A card that names the key only in its body (example: #4466 for dl-b58b7780) was invisible, so one user request could get a second card. Read from the code, not a live run.

## 5 whys
1. Why a second card? The key was in no title.
2. Why only titles? #4447 read one cheap list call (titles, limit 1000) for all keys.
3. Why not bodies? Bodies make that call grow with the board.
4. Why not caught? Tests used a titled card only; no body-only case existed.
5. Why did it matter? The key also sat in the #4293 hold and the RETIRED-KEY alarm, which had the same blind spot.

## Options
Reddit: not asked (internal state). A: read every body in the title call (grows with the board). B: more hand rows in CLAIMS.carded (misses the next body-only card). C: one gh body search per candidate key (chosen; only cardless old keys, a handful).

## Fix
- body_hit(KEY): gh issue list --search '"KEY" in:body', all states, each repo of title_repos. A hit writes the key to CLAIMS.carded and files nothing. A failed search files nothing (fail closed, like unreadable titles).
- pick: a carded user key at the claim limit writes no user-flag row (leaves the hold).
- worker-alarm still_out: a carded key leaves RETIRED-KEY.
- Tests: tests/runner/test_p0_step_user_key_card.py, tests/test_worker_alarm_retired_keys.py. Mutants (no body check, no hold exit, no fail-closed) each fail a test.
- Not checked live: that a GitHub body search finds a dl- key word for word (quoted phrase used). Proof signal: no key with two cards; log lines "card filed" only for bodyless keys.
