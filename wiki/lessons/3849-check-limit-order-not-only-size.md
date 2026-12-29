# Lesson: check that a limit line exists above the step, not only its size (#3849)
Topics: gsu

A size check passes when the `# limit` line sits below the step, though the file is then harder to read. The order rule (limit above its step) is a readability rule the card asked for: the parser gives the same limit either way. Test position and value separately, and let the test take file arguments so a temp copy proves the failure case.
