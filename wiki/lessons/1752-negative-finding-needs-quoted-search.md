# Lesson: a "none" in an automatic note must quote the search output kept as evidence (#1752)
Topics: board-and-github
<!-- Index: Lesson: a "none" needs quoted search output (#1752) -->

The claim gate refused QA notes that said "none" (no follow-up cards, no bugs): it cannot check an absence. Now `tools/write-qa-notes` writes the search and its output ("follow-up search for #N: 0 matches in K issues ...") into the kept evidence file and the note quotes that line with "The command output in evidence 1 says ...". A refused note is an alert plus a retry, not a failed unit: exit 1 only when the run itself fails (gh down).
