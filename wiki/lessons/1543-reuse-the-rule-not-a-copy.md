# Lesson: when two gates need one rule, import it, do not copy or approximate it (#1543)
Topics: security workers

The guard carried reviews by patch-id while carry-pr-ok carried files by tree equality: two rules, one looser. The guard now loads carry-pr-ok as a module (SourceFileLoader, the file has no .py) and calls why_not. Gotcha: set CARRY_GIT_DIR before the call, else it reads the tool's own repo.
