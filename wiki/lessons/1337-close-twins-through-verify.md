# Lesson: a twin card is closed through Verify, not with board move Done (#1337)
Topics: board-and-github
<!-- Index: Lesson: a twin card is closed through Verify, not with board move Done (#1337) -->

The board lint found two Queued cards whose work was already on main through an older card (#1402 and #1372). `tools/board move N Done` refused both: "is open: use 'board verify N' (auto-closes after 48 h), or --user-asked if the user said to close it". The reason is #167: finished work waits in Verify, and only the user's word closes a card early. `--user-asked` would have been false, because the user had not asked.

What worked: post the evidence first (`tools/secretary say`), then `tools/board verify N NOTE --test FILE`. FILE holds only a request, which the claim gate never counts as a claim: "Read my comment above. Reply ok to close this card as a twin of #M, or problem if it asks for more than #M does." The user can close it early with ok; with no reply, qa-close closes it when the QA watch is due.

Check: before closing a card, ask "did the user say so?". If not, use `board verify` with request-only steps.
