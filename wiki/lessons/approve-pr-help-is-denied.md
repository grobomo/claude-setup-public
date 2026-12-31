# Lesson: "tools/approve-pr --help" is refused by the deny hook; read the docstring (#4489)
Topics: workers security
<!-- Index: Lesson: approve-pr --help is denied, read the docstring (#4489) -->

modules/claude/continuous-work/deny-pipeline-actions.py allows only the form "tools/approve-pr N REASON". Any other argument, including --help, is refused as a pipeline action.

Rule: to learn the usage, read the docstring at the top of tools/approve-pr, not run it with --help.

Check: `head -30 tools/approve-pr`.
