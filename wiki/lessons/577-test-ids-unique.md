# Lesson: grep a new test ID before using it; a short prefix may be taken (#577)

I named the new priority tests PR1-PR8. The suite already had "PR1 form: Auto first..." (#500), so a FAIL line "PR1" would point at two tests. Nothing checks IDs are unique; I only saw it because both printed side by side. Fix: renamed mine PM1-PM8.

Check: `grep -c '"PM[0-9]' tests/FILE` returns 0 before you pick a prefix.
