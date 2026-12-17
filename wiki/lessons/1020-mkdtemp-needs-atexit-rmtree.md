# Lesson: a Python test's tempfile.mkdtemp() leaks unless you register the delete in the same line of thought (#1020)

`tempfile.mkdtemp()` never deletes anything: 18 tests left a `/tmp/tmpXXXX` folder per run (test_client_errors left 7). Fix: a tiny `_tmp()` helper that calls `atexit.register(shutil.rmtree, d, True)`, so a test whose body is top-level code needs no big `try/finally` re-indent. `TemporaryDirectory()` or `addCleanup` do the same where the structure allows.

Measure with a private empty `TMPDIR` and `ls` it after the run. `tests/test_py_mkdtemp_cleaned.sh` now fails any test file with `mkdtemp(` and no `rmtree`/`addCleanup` (opt-out: `keeps-tmp: REASON`).

Check: `bash tests/test_py_mkdtemp_cleaned.sh`.
