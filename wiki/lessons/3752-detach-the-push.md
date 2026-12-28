# Lesson: run a slow push as one detached job, then end the turn (#3752)
Topics: workers

A pre-push hook can outlast a tool call. Wrap push plus PR open in one setsid job that writes a status file; test survival by killing the caller's process group.
