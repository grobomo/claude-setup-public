# Lesson: a test that overrides every command never runs the defaults, so test one path with the overrides unset (#4279)
Topics: workers testing

PR 3833 added a job whose default gh path pointed at a file that does not exist. Its test set PROGRESS_GH (and the other command overrides) to fakes, so the default code never ran. A fake placed first on PATH tests the real default and still keeps the test offline.

Check: for a tool with command overrides, add one test with the override unset and a fake on PATH; mutate the default and see it fail.
