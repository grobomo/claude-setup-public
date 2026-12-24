# Lesson: seed a marker file instead of asking the model to write one (#2780)
Topics: testing

A scope check that needs the model to save memory also tests whether `-p` writes memory. Seed the file yourself and only ask the model to read it: one thing under test.
