# Lesson: a new shared tools/*.py module must be added to every test that copies tools into a temp dir (#3942)
Topics: testing ci

Moving a rule into a shared module (tools/ci_state.py) is the easy part. Many tests copy a hand-picked list of tools into a temp `tools/` dir and run them there (tests/test_merge_train.sh, tests/test_hand_merge_pr.sh and four more). The new import fails only in those copies, with errors far from the cause (a missing state file, "fail=12"). Before pushing, grep the tests for a module the changed tool already imports (here `refresh_slot.py`) and add the new file next to it on each copy line, then run those tests.

Second point: a rule that several gates must share needs a lint, not only a helper. Each tool had grown its own loop over statusCheckRollup, and the copies drifted (#1781, #3931). tools/lint-ci-state-helper refuses any new raw loop, so the next copy is caught before review.
