# Lesson: the sub-task that folds a timer adds its retired-units line (#2558)
Topics: workers
A split card said not to edit retired-units.txt, so PR 2247 dropped the label-issue-types line and the old timer stayed enabled (#2526). The rule now lives in SPLIT_RULES: the fold sub-task adds its own line; later PRs rebase and keep both.
