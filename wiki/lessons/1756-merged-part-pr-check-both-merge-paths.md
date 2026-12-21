# Lesson: a title rule added to one merge path must be tested on every path that merges (#1756)
Topics: workers testing

#1587 made "(PR n of m)" partial in skip_verify, but the worker-PR path in tools/route-merge-green-prs still tested the note for the text "part of", so a "(PR 1 of 2)" worker PR still moved its card to Verify. Only the manager-OK path used the note as is. Also: a card in Now with no route row sat there for good, because the assignment check only reported it (#1756).

Check: grep for every caller of the helper (`skip_verify`) and give each caller a test with the new title form.
