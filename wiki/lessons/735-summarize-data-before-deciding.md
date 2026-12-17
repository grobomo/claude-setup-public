# Lesson: ship the analysis tool with the data logger (#735)

A logger with no reader leaves the "after 24 h, summarize" step as ad-hoc work. `tools/summarize-cpu-load` turns the CSV into one phone-width table, so the later decision (raise the limit or gate on CPU) is one command away.

**Lesson:** when a card collects data for a decision, add the small reader and its test in the same series. Test the reader with a bad row and an empty file, and break one comparison on purpose (`tools/run-mutation`) to prove the test notices.
