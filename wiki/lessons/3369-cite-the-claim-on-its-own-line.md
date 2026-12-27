# Lesson: a claim line cites its evidence entry on that same line (#3369)
Topics: planner
<!-- Index: Lesson: cite evidence on the header line (#3369) -->

The planner header says "starved" with no tag, so the gate saw an uncited claim. Add "(evidence 1)" to the line; the tag does not match the "Evidence:" list regex, so it adds no entry. Test the tag AND that evidence_entries() still returns one path.
