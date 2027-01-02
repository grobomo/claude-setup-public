# Lesson: put a writer-reader contract in one shared module (#4519)
Topics: workers testing

The schema a run must end with is imported by the launcher, the runner and the router from one file, so they cannot drift. In router tests, also run the mutation that ignores the new field, to show the new path is what the test exercises.
