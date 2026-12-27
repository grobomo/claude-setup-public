# Lesson: a new file in a module only passes the README-parts test once it is git added (#3542)
Topics: workers testing

tests/test_console_runner_readme_parts.sh lists parts with `git ls-files`, so a new file with a README bullet fails as "stale bullet" until it is staged. Also: my checkout was behind origin/main (run_survey.py was missing), so I used a worktree from origin/main rather than switching a dirty clone.

Check: `git add` the file, then `bash tests/test_console_runner_readme_parts.sh` prints ok.
