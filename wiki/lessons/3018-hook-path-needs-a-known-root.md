# Lesson: a hook command in a shared settings file needs a root it can resolve, so use "$CLAUDE_PROJECT_DIR" in double quotes, not a relative or absolute path (#3018)
Topics: workers testing

A relative path in a hook command resolves against the session's cwd, which a run may not share with the repo; an absolute path leaks a home dir and breaks on another machine (rule 8). The hooks docs (code.claude.com/docs/en/hooks) define `$CLAUDE_PROJECT_DIR` as the dir the session started in and say to double-quote it in shell form. Prove it by running the exact command string from the JSON with `sh -c` from another cwd (here /tmp): #3018 did that and saw one pain-raise on the 2nd identical failure.
