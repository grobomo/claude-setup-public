# Lesson: a duplicate check must ignore words every card shares, such as an area prefix, a file extension or a numbered name (#3499)
Topics: board-and-github testing

- Wrong: `board add` refused real new cards as twins of open ones on weak evidence: the shared title words were "survey" plus "pin-of-1199" or "py", only the area prefix "Console runner:", or the only shared path was a README.md.
- Rule: count as twin evidence only words and paths that say what the task is. Drop file extensions and "-N" numbered names from the terms, drop the shared area prefix when both titles start with it, and drop README.md paths. Test each weak case plus a real twin that must still be refused.
