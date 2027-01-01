# Lesson: when a job acts on a machine list (review fixes), build its text from that list with a tool and gate hand-written copies against it (#4654)
Topics: workers

A hand summary of a review kept the first visible FAIL and dropped two model-found fixes, three times in a row (RCA 0159). tools/takeover-job-text quotes every open item; tools/delegate refuses a takeover job missing one. Gotcha: compare after the same normalising the tool does (whitespace, quote marks, path descriptions), or the tool's own output fails the gate.
