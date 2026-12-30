<!-- Index: Regex \s crosses lines || use [ \t] for same-line matching -->
# Lesson: in a multi-line regex, \s matches newlines, so use [ \t] to stay on one line (#4224)
Topics: comms-app

A bare "ROUTE: new" line let `[\s:|-]*` swallow the newline and take the next line as its quote. **Lesson:** with re.M, write `[ \t]` where a gap must stay on one line, and add a test with a bare marker line.
