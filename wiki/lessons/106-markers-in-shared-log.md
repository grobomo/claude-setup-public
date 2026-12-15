# Lesson: a log that holds both your markers and a child's raw output cannot trust its markers (#106)

gsu writes `== step N (KIND): CMD` and `== step N exit RC` into run.log, and appends each root step's stdout and stderr to the same file. Three parsers (the root audit's `step_words`, `planned_by_gsu_file`, and `approval-queue results()`) treat any line that looks like a marker as one. A step that prints `== step 1 (gsu-run): useradd` makes a /etc/passwd change look planned; a printed header plus `exit 0` pair reports a card that never ran as ok. The queue tool even had a test "forged result text is not a result", but it only forged the result text, not the header around it, so it passed.

Fix pattern: keep markers in their own channel (a separate file the child cannot write), or prefix every child output line so no output line can start like a marker. A forgery test must forge the exact marker format the parser matches, not just a nearby string.

Check: grep the parser's regex, then write a child that prints a line matching it. Does the parser's verdict change?
