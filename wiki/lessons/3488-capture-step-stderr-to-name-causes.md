# Lesson: to name a failed step's cause, capture its stderr to a temp file, replay it, then parse it (#3488)
Topics: clock pain

A step's stderr goes straight to the journal, so the summary line cannot see it. Redirect it to a mktemp file, `cat` it back to stderr so nothing is lost, then sed the known patterns (here "skip X" and "X timed out") into the summary. Same pattern as fill-pain-inputs stdout (#3460).
