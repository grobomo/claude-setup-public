# Lesson: test a collector the way its unit runs it: cwd /, defaults, no repo env (#3364)
Topics: testing deploy-and-services

The planner feed collector passed every test, yet its ci, titles and pain sources failed under the planner unit: each test set a fake command per source, so the real defaults never ran. Under systemd the cwd is /, so `gh run list` had no git repo, `gh issue list` had no repo to name, and run-pain-detectors had no PAIN_INPUTS_DIR.

- Rule: give each default a test that runs it from cwd / with only a fake tool on PATH (a fake gh that exits 1 outside a git repo shows the cwd bug).
- Rule: a child of a capped run gets only the time left (a deadline), not its own fixed timeout.
