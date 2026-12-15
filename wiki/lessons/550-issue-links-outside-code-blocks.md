# Lesson: "#N" inside a code block is plain text on GitHub; put "see #N" outside it (#550)

The queue ask lists cards in a ```text block so the lines stay 38 columns on the phone. GitHub does not autolink "#6" there, so the user cannot tap through to a card that needs their own step. Checked with GitHub's render API (`gh api markdown -f mode=gfm -f context=OWNER/REPO -F text=@FILE`): `#6` in the code block came back as plain text, `- see #6` in a list came back as a link to the issue. So the ask keeps the aligned list in the block and adds a short "- see #N" line per card the user must open.

A second point from the same card: when a filter drops items (skip cards without steps) and a cap keeps the first five, filter first. Capping first lets skipped low-numbered cards take the slots. Test it with skipped cards that sort before the kept ones.

Check: in tests/test_approval_queue_ask.sh test 8b greps "- see #21" outside the code block; in tests/test_approval_queue.sh test 47 feeds #1 #2 before 31-37 and expects 31-35.
