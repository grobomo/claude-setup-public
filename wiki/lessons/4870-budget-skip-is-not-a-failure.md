# Lesson: a call skipped by our own time budget is "unknown", never a failure that fails open (#4870)
Topics: workers
<!-- Index: Lesson: budget skip is not a lookup failure (#4870) -->

Fail-open code catches the timeout that gh raises. When a run budget raises the same exception for calls it never made, every fail-open path alerts on the run that is already short of time. Tell the two apart (deadline passed) and let the caller wait for the next run. Test each fail-open path once with an expired deadline and once with a real error.
