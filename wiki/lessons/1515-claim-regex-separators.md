# Lesson: a count regex must allow only separators between the word and the number (#1515)
Topics: workers testing

The grader read "PASS  R0 the add ran" as "passed 0" because `\D{0,3}` let letters sit between "pass" and the digit. Allow only `[ \t:=]{0,3}`, and skip lines in a mutation section (its "passed 2 failed 1" is the mutant run). Test the false positive with a real body line.
