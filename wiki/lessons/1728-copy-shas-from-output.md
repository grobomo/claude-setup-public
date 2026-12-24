# Lesson: copy shas and paths only from tool output, never from memory (#1728)
Topics: workers board-and-github

On a review of #2375 the manager cited a merge commit and a kept-output file from memory. Both were wrong, so a second comment had to say "Correction: the commit on main is d73f9091a, not bd8c8b6d4, and the file I cited does not exist". The review itself was right, but the wrong evidence made it look unchecked and cost a comment.

Rule: a sha or path in a comment is pasted from the output of a command run in the same turn (`git log`, `git rev-parse`, `tools/keep-output`). Do not retype it and do not reuse one from an earlier turn.

Check: before posting, find each sha and path in the tool output on screen. If you cannot, run the command again.
