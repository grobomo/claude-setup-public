# Lesson: in test-modules.yml, name each test file; a file glob or a loop hides it from select-ci-jobs (#1997)
Topics: ci testing
<!-- Index: Lesson 1997: CI paths name files, not globs || ci -->

After the worker-alarm suite split into five parts (#1994), a PR that changed only one part ran every CI job. Two reasons, both in tools/select-ci-jobs: it reads on.push.paths globs as prefixes, so `"tests/test_worker_alarm_*.sh"` becomes the prefix `tests/test_worker_alarm_`, which matches no file (only a `dir/**` glob works); and the runner calls `test_worker_alarm_$p.sh` in a loop, so no job names the parts. An unclaimed file fails open (run all), so nothing went red; it only wasted minutes.

Rule: list each new test file literally in on.push.paths and in the YAML of the job that runs it (a comment is enough). Check with `echo FILE | tools/select-ci-jobs .github/workflows/test-modules.yml`: it must print the job, not `["*"]`.
