# RCA: the pin word gate refused the merge sweep's board verify (#4763)
<!-- Index: RCA: pin word gate blocks the merge verify || fixed in #4763, part of #1728 -->

Found: 2026-12-30, from the #4288 merge alert. Part of #1728. The evidence draft was not attached to the card run; this text is rebuilt from the card and the code.

## Symptom
PR 3857 merged. The sweep then ran `board verify` for #4288, which posts the PR's How to test through `secretary say`. The worker had written "pinned worker's" in the steps. The pin word gate (dl-308ff39a, PR 3844, `no_pin_word` in tools/secretary) refused the post, `board verify` exited 2, and #4288 stayed in Now until the manager re-posted the steps by hand.
Check: tests/test_pin_word_merge_verify.sh B1 posts such steps through the board's own call and expects exit 0.

## 5 whys
1. Why did #4288 not move? The verify post was refused, and `board verify` posts before it moves the card (nothing moves on a refusal).
2. Why was the post refused? The gate was written for the manager's own words, but the steps are worker text the tool relays.
3. Why did the gate judge a tool post? `say` decides "manager words" from the speaker. #4298 made the sweep's env SECRETARY_SPEAKER=router exempt, but only `route-merge-green-prs` set it; any other caller of `board verify` (route-act verify-merged, a hand run) still posted as the manager.
4. Why did nobody see the word before the merge? Nothing read the steps before the merge, so the first reader was the post-merge gate, when the worker can no longer fix it.
5. Why no test? The gate test used the manager's say; no test ran a merged PR with the word through verify.

## Options
A: only exempt the sweep (done in #4298; leaves other callers). B: drop the gate for steps everywhere (loses nothing, but the worker still writes a banned word into the user's phone steps). C: exempt the relay in `board` itself AND send the PR back before the merge (chosen).

## Fix
- tools/pin_word.py: the one rule (`has_pin_word`), used by secretary `no_pin_word` and the sweep.
- tools/board: `secretary_say(..., relay=True)` for the test steps sets SECRETARY_SPEAKER=router for that call, so every caller of `board verify` posts worker text as a tool post. The reason of `board block` (typed by the manager) stays judged.
- tools/route-merge-green-prs: before the merge gates, a PR whose How to test holds the word outside backticks, double quotes and '>' lines is not merged and is sent back once per text, with a marker comment "say assign". A body edit alone clears it (`body_fixed`); no push is needed.
- The manager's own `secretary say` with the word is still refused (B2).
- Proof signal: no "board verify ... failed" alert caused by the pin word; log line "How to test holds the word pin; sending back once" in the sweep log.
