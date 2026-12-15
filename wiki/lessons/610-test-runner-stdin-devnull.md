# Lesson: the test runner must start every suite with stdin from /dev/null (#610)

`tools/run-local-tests` ran each suite with the caller's stdin. A suite that reads stdin hung forever when the caller (a worker session, a pipe) kept stdin open. The fix passes `stdin=subprocess.DEVNULL` in the one `subprocess.run` call, so a reader gets EOF at once. Test T15 holds stdin open for 30 s and runs a suite that does `cat`; it must finish with ok. Removing the fix made T15 fail (mutation check).

Gotcha: `route-act` itself has no `cat`. The `cat` is the fake worker stub `as2` in `tests/test_route_adapters.sh`; it reads the prompt that route-act pipes in, so it is meant to read stdin and was left alone.

Check: `bash tests/test_run_local_tests.sh` passes (T15 included).

Source: card #610 report from claude3 on PR 389; the `as2` stub in `tests/test_route_adapters.sh`; PR 421 worker report (15/15, mutation caught by T15).
