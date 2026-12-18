# Lesson: a CI-coverage check must count every way a test can run, or it hides gaps and adds noise (#1311)

The check only looked at `*.sh` and only at workflows, so Python module tests were never checked, and shell tests that run through `tools/local-tests.d` were listed as "not run" by mistake. When a check grows a new way to count a test as run, re-read its exception list: 8 entries became redundant. Test the new column too: a path in the conf prefix column must not count, only the command.

Topics: testing shell-and-scripts
