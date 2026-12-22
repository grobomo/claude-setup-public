# Lesson: re-grep a card's site list; its line numbers and callees drift (#2221)
Topics: testing

The card named report-ci-health:78 as one of our tools, but on current main it is `gh api` (leave alone), and other lines had shifted. Match each hit by callee, not by line number. Test a tail change with a fake callee that prints a 30-line traceback; a mutation back to `[:200]` must fail it.
