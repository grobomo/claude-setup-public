# RCA: self-change send-back posted untagged, read as the user (#5102)
<!-- Index: RCA: untagged Python gh comments || fixed in #5102, part of #4843 -->

## Symptom
PR 4263 got a comment starting "Self-change review: changes at ..." with no speaker tag. The secretary took it as the user's and filed item 11306. Yet tests/test_comment_tags.sh said "checked 6 comment calls, 0 bad".
Check: bash tests/test_comment_tags.sh now scans 11 calls and fails when the tag in tools/review-self-change-pr is removed.

## 5 whys
1. Why a user item? All posts use one account; the tag is the only speaker marker (TAG_RX in tools/secretary), and this body had none.
2. Why no tag? tools/review-self-change-pr calls gh("pr", "comment", ...) in Python and was written without one.
3. Why did nothing catch it? The #1207 guard greps only shell text "gh pr comment"; a Python list-arg call never matches.
4. Why was the guard shell-only? It was written against the shell callers that existed then; nobody asked what other call shapes exist.
5. Why did it stay green? "checked N calls" counted only what the regex found; a blind spot looked like a pass.

## Fix
- Tagged the send-back ([L4 self-change-review]) and three more untagged Python sites: tools/move-manager-cards, tools/fix_worked.py, modules/runner/outbox.py (gh_target tags untagged text). tools/route-start was already tagged.
- The test now also scans gh("issue"|"pr", "comment") and [gh, "issue", "comment"] calls.
- Mutation: removing the tag fails the test.
- Open: other shapes (a gh wrapper taking a joined string) are still not seen; the count line makes a drop visible.

## System that prevents it
Enforced by: tests/test_comment_tags.sh (fails on any untagged shell or Python gh comment call)
Proof signal: untagged gh comment calls in tools/ and modules/: 0
Check: bash tests/test_comment_tags.sh
