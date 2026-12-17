# Lesson: a client timeout needs a second signal before it may blame the server (#959)

The user got "the server is slow" after 90 s, but the server journal showed no request at all in that time, not even the 5 s pings: the request never arrived (#954, part of #947). A timeout alone cannot tell "never arrived" from "slow". The page now notes when its last ping started and when one last succeeded; a timeout with no successful ping during the wait says "could not reach the server". A retry after such a failure must not make a second issue, so the new-issue call carries a client-made id and the server returns the first issue for a repeat id.

Check: `python3 -I modules/comms-app/tests/test_repeat_new_issue.py` (two POSTs, one issue; the texts as page-source checks) and the #959 case in `tests/take-screenshots.py` (browser).
