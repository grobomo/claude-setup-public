# Lesson: a folded unit must load each job's env file inside that job's subshell (#1885)
Topics: monitoring

Folding units into one service with several EnvironmentFile= lines gives every job the union; the last file wins on a shared name (REPO_OWNER). Load the file in the job's own subshell, parse it as KEY=VALUE (never source it), and test with two files that set the same name. Job-only paths (CLAUDE_BIN) belong in the job's file or a PATH fallback, not in the shared unit.
