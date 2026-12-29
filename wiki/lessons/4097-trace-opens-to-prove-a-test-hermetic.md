# Lesson: prove a test is hermetic by faking HOME and XDG_* and tracing every path the tool opens (#4097)
Topics: testing

tests/test_audit_manager_role.sh passed in CI but failed by hand on a host with real state: after `unset MANAGER_DUTIES_LOG` the tool fell back to the real duty ledger under ~/.local/state and printed this host's duty counts into an exact-output check (same family as lesson 617).

- Fix the class, not the one env: export `HOME` and `XDG_STATE_HOME`, `XDG_CONFIG_HOME`, `XDG_CACHE_HOME`, `XDG_DATA_HOME` into the temp dir at the top of the test, so every default path lands in a fake.
- Prove it: run the Python tool under a small wrapper that calls `sys.addaudithook` and logs every `open` event (it fires even for a missing file), then fail on any path under the real HOME outside the repo. No strace needed (docs.python.org/3/library/sys.html#sys.addaudithook).
- A mutation that only changes the fallback after `os.environ.get(...) or` survives once the env is faked; mutate the env lookup itself so the tool really reaches for the real path.
