# Lesson: in a shell test that evals check strings, wrap any `exit` in a subshell, or a failing check kills the whole test with no FAIL line (#2618)
Topics: testing shell-and-scripts

#2618 deleted six unit files that `cleanups.timer` had replaced (#1874). The new check in `test_disk_monitor.sh` used `for ...; do [ ! -e F ] || exit 1; done` as an `eval` string. The mutation (restore one timer) made the script stop silently with exit 1: `eval` runs in the main shell, so `exit 1` ended the test before `check` could print FAIL. Wrapping the loop in `( ... )` gives the expected `FAIL retired ... unit files are gone`.

Also: once a job is folded into another runner and a `retired-units.d` line disables it on install, its old unit files are dead weight; delete them and add a "stays deleted" test, but keep any file another installer still copies (here `snapshot-disk-fill.*` for workers).
