# Lesson: when any of several candidates can clear an alert, check them all before reporting the negative (#4888)
Topics: testing

A loop that returns on the first candidate with any status lets sort order decide the answer. Collect the negatives, return a positive at once, and report a negative only after the loop. Test it with the negative candidate sorted first.
