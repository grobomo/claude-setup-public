# Lesson: a new clock job touches six places, not one (#3084)
Topics: testing deploy-and-services

A clock user job needs: the script and its .json (timeout small: the budget test caps the sum), a test plus a tools/local-tests.d conf, an org chart entry (howto and view, then tools/render-agent-org-chart), a job page in wiki/howto, and a line in the user-jobs README. A tool that posts needs a row in tests/claim-gate-posters.txt, and a state file uses write_atomic. Run tools/run-local-tests early: each missing place shows as one FAIL.
