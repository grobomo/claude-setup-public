# Lesson: build the note and its kept evidence from one list (#1676)
Topics: testing

A gate that checks note claims against a kept file fails when the two are written by separate code (#1652 kept counts, the note said "fixed"). Make one function return the lines; the note and the kept file both use it. Test: every note bullet is a line in the kept file.
