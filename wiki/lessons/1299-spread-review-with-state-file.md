# Lesson: mark a unit done only after its side effects land (#1299)

A long job spread over days keeps a state file of finished units. Write the unit's name after its cards are filed, not before: a crash then repeats one unit (maybe a duplicate card) instead of silently losing it.

**Lesson:** a resumable batch fails safe when "done" is recorded last.

Topics: workers testing
