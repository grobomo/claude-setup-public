# Lesson: a record that changes an older rule must be findable from the older record, so lint the back-link (#4703)
Topics: wiki-and-docs workers

A reader (or an agent) who opens 0188 saw only 0188's rule; the change in 0254 was one-way. Forward links ("Amends: 0188") are cheap to write but useless to the reader of the old record. tools/check-decision-amends makes the back-link ("amended by 0254" in 0188's Index NOTE) a test, not a habit.
