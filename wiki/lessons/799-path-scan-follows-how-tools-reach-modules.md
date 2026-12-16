# Lesson: a job's path scan must follow how a tool reaches a module (#799)

PR #784 changed modules/comms-app/ask_rules.py but CI skipped the `secretary` job. tools/secretary imports ask_rules through `os.path.join(..., "modules", "comms-app")`, so the module path never appears as one literal string, and the path regex could not see it. The job also names only its tests, so tools/secretary was a second-level file whose text was never read. tools/select-ci-jobs now reads `"modules", "A"[, "B"]` as module path modules/A[/B] and scans each tool found at the second level once more for modules/ paths.

Check: when a CI job selector matches paths by text, list every way a tool can name a module (literal path, os.path.join, sys.path.insert, shell variables) and add a fixture test for each. Test the real workflow with a file that a tool imports indirectly.
