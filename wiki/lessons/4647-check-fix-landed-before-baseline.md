# Lesson: before a before/after test, check whether the fix already landed during the baseline (#4647)
Topics: testing general

Method a (fewer gh calls) of #4160 named a cause that #4536 had already fixed at 03:46, while the baseline ran (03:43-04:03). Run `git log --format=%ci -- FILE` on the file the method changes and compare it with the baseline window before writing new code; the "before" may already be partly "after". Also note the time of day of each window: a busier hour can hide a real drop (gh -44 percent, PSI flat).
