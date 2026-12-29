# Lesson: a check the helper already does makes the mutation test pass for the wrong reason (#3943)
Topics: testing comms-app

The job first called `open_notes()`, which already drops answered notes, so deleting the job's own open-only check was NOT CAUGHT. Fix: read the wider list (`notes()`) and keep the check in the job. If a mutation survives, ask whether the line is dead code, not only whether the test is weak.
