# Lesson: a quote from a repo file needs that path:line as its own Evidence entry, not a copy in a bundle (#4101)
Topics: board-and-github testing

The claim gate judges each claim against one entry (lesson 1950). A wiki line cited in prose but missing from the Evidence list has no entry to match. List it: the gate checks a repo-relative path:line exists. Test a gate path with a trigger word ("because"), or the claims hook never runs and the test passes on broken code (RCA 0051).
