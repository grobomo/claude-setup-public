# Lesson: after a script edits several files, check each one is in the diff (#574)

For #574 one Python heredoc edited two files (the UX principles page and the comms-app README). It asserted the anchor text in both, but only had `open(...).write()` for the second; the first change was silently lost. The asserts passed, so nothing looked wrong.

`git diff --stat` right after showed 5 files where 6 were expected, which caught it before the commit.

Check: after any scripted multi-file edit, compare `git status --short` with the list of files you meant to change; a missing name means a missing write, not "no change needed".
