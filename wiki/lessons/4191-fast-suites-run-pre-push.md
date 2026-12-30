# Lesson: a suite that takes seconds and guards a file kind should run pre-push (#4191)
Topics: testing workers

Pre-push runs only suites tagged `# local-only`, so an untagged suite waits for CI. Two pain suites (175 ms and 2.7 s) guarded wiki/rca/ but were untagged: three PRs went red in CI and burned their fix runs (RCA 0070). Tag every fast suite that guards a file kind, and test the tag with a scratch repo (tests/test_pre_push_new_rca.sh).

Check: `tools/run-local-tests --pre-push --list wiki/rca/x.md` lists test_catalog.py and test_rca_cases.py.
