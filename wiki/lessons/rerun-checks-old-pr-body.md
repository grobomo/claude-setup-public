# Lesson: rerunning a pull_request check re-reads the OLD PR body (#4489)
Topics: workers board-and-github
<!-- Index: Lesson: rerunning a pull_request check re-reads the old PR body (#4489) -->

The Live check lint reads `github.event.pull_request.body` (.github/workflows/lint-live-check.yml). A rerun reuses the original event payload, so it lints the body as it was when that run started. A rerun of a failed run kept failing on the old Live check path although the body had been fixed, and the PR looked stuck. (Observed; GitHub docs say a rerun uses the same GITHUB_SHA and GITHUB_REF as the original event.)

Rule: to re-check an edited body, rerun the newest run (the body edit starts one) or edit the body again. Never rerun an old run.

Check: edit the body, then look at the newest run, not a rerun of an old one.
