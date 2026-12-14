# Lesson: before deleting a tool, list what only it ran or used (#287)

tools/ship looked like "just a push script", but its conf was the only runner for 34 test commands that CI never ran. A plain delete would have dropped them silently. One test (secretary links) also used `tools/ship` as a file that must exist, and failed once it was gone.

- Before a delete, grep the whole repo for the name, and diff "tests the tool ran" against "tests CI runs".
- Keep the data (the path -> test map), replace only the runner.
- Run the full suite of every file that mentioned the name, not just the new test.

Check: `grep -rn OLDNAME . --exclude-dir=.git`, then run each test that matches.
