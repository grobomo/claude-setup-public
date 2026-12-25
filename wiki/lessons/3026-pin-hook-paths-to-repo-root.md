# Lesson: pin hook paths to the repo root, not to an env var the CLI sets from cwd (#3026)
Topics: runner

CLAUDE_PROJECT_DIR is the directory the session started in (code.claude.com/docs/en/hooks). The unit starts claude in the home dir, so a role hook `$CLAUDE_PROJECT_DIR/modules/...` pointed nowhere, python3 exited 2 and no pain was raised. run-task now rewrites it to its own repo root when it writes RUN_DIR/settings.json. **Lesson:** a hook that fails closed on a missing script looks like "no hook"; test the written command from a foreign cwd.
