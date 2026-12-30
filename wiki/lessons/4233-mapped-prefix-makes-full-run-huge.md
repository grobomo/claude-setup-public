# Lesson: a conf line on a whole directory prefix makes run-local-tests run 100+ suites (#4233)
Topics: testing workers

Card #4218 added tools/local-tests.d/correction-rules.conf. Its lines point at three files, but run-local-tests also matched the broad modules/comms-app/ lines from other confs, so a run on those files listed 102 suites and passed the 10 min call limit ("did not finish"). The real send-back cause was tests/test_py_mkdtemp_cleaned.sh: a bare tempfile.mkdtemp() in the new test. 1cdb9ac fixed it with TemporaryDirectory.

Check: run the one lint that names the failure (bash tests/test_py_mkdtemp_cleaned.sh), then the new test alone with `tools/run-local-tests --test FILE`. Do not wait on the whole mapped run.
