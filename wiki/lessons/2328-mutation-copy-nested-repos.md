# Lesson: a copy list from git -o names an untracked nested repo as "dir/", skip it (#2328)
Topics: testing

`git ls-files -o` lists an untracked nested repo as one `dir/` entry, so `cp -a --parents` copies the whole repo. Skip entries ending in `/`. Also: a test fixture that holds an unsafe line trips the repo-wide scan itself; build the string from a variable.
