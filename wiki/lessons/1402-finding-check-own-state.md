# Lesson: before calling a linked issue a finding, check whether it already has its own owner, such as its own QA watch in Verify (#1402)
Topics: board-and-github deploy-and-services

A QA note for #1115 was held for "open bug #1165", but #1165 had shipped and sat in Verify with its own watch, so the alert only made work for the manager. An open issue is not an unhandled one: its board column says who owns it. Read the board once for all candidates (not once per bug), and if that read fails, keep the finding (fail safe: an alert too many beats a silent note).
