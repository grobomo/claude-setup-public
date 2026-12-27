# Lesson: build a steps file's pin list from what the installer copies now, not from the card text (#3512)
Topics: deploy-and-services testing

<!-- Index: Lesson 3512: derive the gsu pin list from the installer -->

The card named only a few files; the installer on main also copies run_survey.py, run_change.py, pw_driver.py, render-consent and the consent profiles (#3475, #3480). A pin list written from memory would leave the root install reading unpinned files. Read the installer's own copy lines and make the test read them too (tests/test_queue_3512_steps.sh): a new copied file without a gsu-file line fails the test. Also check the allowlist: every destination folder needs a `file-prefix` line, or `approval-queue plan` refuses the step.
