# Lesson: a README coverage test should list files with git ls-files, not a glob (#2369)
Topics: testing wiki-and-docs

A glob over the top level (as in tests/test_runner_readme.sh) misses files in subdirectories and sees untracked junk such as `__pycache__`. `git ls-files DIR` gives exactly what is shipped, including `lib/policy.py`, so the README must name each by its path under the module. Guard against an empty list, or a wrong path makes the test pass silently.
