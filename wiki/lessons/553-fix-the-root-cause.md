# Lesson: fix the root cause, not the symptom (#553)

P0 #450 fell from Now to Queued (#552) because Now was built only from fresh task lines, and the manager's line expired in a context reset. The symptom fix was to re-run `tools/doing` by hand; it would break again at the next reset. The root cause: Now depended on one Claude's line, while a P0 is by definition worked on. The fix (#553): `sync-now` also reads STATE/P0 and keeps that card in Now (Verify and Done still win).

The user (#552): "always fix the root cause". Ask "what made this state possible?", not "how do I get it back?".

Check: write P0 with the card, no task line, run `tools/board sync-now`: the card stays in Now. Remove the P0 line from the code: test 34n fails.
