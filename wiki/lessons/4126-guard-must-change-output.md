# Lesson: a guard inside a try/except is not testable unless failing it changes the output (#4126)
Topics: testing

A zero check inside `try: ... except ZeroDivisionError` looked redundant: the mutant (guard removed) gave the same output. Order the code so the unguarded failure also loses another key (disk), then a test can see it.
