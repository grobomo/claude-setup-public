# Lesson: give every external tool a time and memory limit (#887)

**Lesson:** a tool you do not control (shellcheck here) can use
unbounded time and memory on one odd input. One 1900-line file grew
past 690 MB and filled the host swap, which stalled the whole router.

- Run it per file, so one bad file cannot sink the rest.
- Cap time (Popen + communicate(timeout), then kill the whole process
  group) and memory (setrlimit RLIMIT_AS in preexec_fn).
- Say "skip ... too big for this host (CI lints it)", not FAIL: the
  host's limit is not a defect in the code. Real findings stay FAIL.
- Tell a limit hit from a finding: real shellcheck prints "out of
  memory" and exits 251 under the cap; no file:line:col lines.
- Test with fakes (a sleeper, an allocator), then remove each limit
  and check the tests fail (tools/run-mutation).

Check: RUN_LOCAL_TESTS_SHELLCHECK_TIMEOUT=1 with a fake sleeping shellcheck prints the skip line in about 1 s.
