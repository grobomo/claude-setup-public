# Lesson: a cleaner that changes a file's format breaks every reader that was not told (#1638)
Topics: comms-app deploy-and-services

The disk cleaner gzipped idle transcripts (#1045), but `claude --resume` reads only `.jsonl`, so any chat idle 2+ days failed with "No conversation found". Fix at the one place that resumes: restore before the call, and fall back to a new chat with a notice if it is still gone.

Check: `grep -rn -- "--resume"` showed most hits are our own tools' flags; only the receptionist calls `claude --resume`. Count real callers before building for all of them.
