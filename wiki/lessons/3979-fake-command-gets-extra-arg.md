# Lesson: a fake command in a feed test also receives the appended argument (#3979)
Topics: testing

run() appends extra args to the command, so a fake like `cat FILE` or `echo JSON` breaks when a PR number is appended. Use `sh SCRIPT`: the script ignores its arguments.
