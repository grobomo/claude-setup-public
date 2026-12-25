# Lesson: a root copy must not locate tools by its own dir; log to the journal and let a user job import (#3130)
Topics: shell-and-scripts deploy-and-services
- Context: the root runner in /usr/local/lib/claude-maint built its master-log path from its own dir, a path that does not exist there, so no failure reached the master log (#2985). Fixing the path would have made root run a tool the user can edit.
- Rule: root writes a tagged journal line (logger); a user job reads only UID 0 lines after a saved cursor and calls the user tool. Validate NAME against a strict pattern before it reaches argv.
