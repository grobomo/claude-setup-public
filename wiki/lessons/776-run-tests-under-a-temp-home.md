# Lesson: run every test suite under a temp HOME (#776)

PR 551 passed on the server but failed in CI: a test read REPO from the host's ~/.config/claude-setup/board.env, which CI lacks. The same test also locked the real ~/.local/state/claude-setup/deploy-main.lock.

Fix: tools/run-local-tests starts each suite with HOME and the XDG_*_HOME dirs inside a fresh empty temp dir (deleted after). A suite that needs config or state must create it itself (REPO=OWNER/NAME, STATE_DIR=$T/state). RUN_LOCAL_TESTS_REAL_HOME=1 turns it off.

Pattern: a test passing only on the author's machine is reading the host. Remove the host (empty HOME) so the test fails where you can see it, not later in CI.

Check: test_run_local_tests.sh T29-T32; mutate suite_env to return the plain environment and T29 fails.
