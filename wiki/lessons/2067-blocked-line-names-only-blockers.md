# Lesson: a "Blocked:" line names only the real blockers, because unblock-cards waits on every #N in it (#2067)
Topics: board-and-github workers

I blocked card #2067 with "waits on PR 1812 (#2046)". I named #2046 only as context: it was the card behind the PR. But tools/unblock-cards reads the newest "Blocked:" comment and waits on every #N and PR N in it. PR 1812 merged, yet #2067 stayed blocked, because #2046 was not closed, in Verify or in Done.

Re-posting the block as "waits on PR 1812 only" let the next tick lift it.

Same family as the lesson [a block note is read by the router](1005-a-block-note-is-read-by-the-router.md): a block note is input for a tool, so write it for the tool.

Check: before `board block N "..."`, read every #N and PR N in the text and ask "must this be done first?". Put context on a separate comment, not in the block line.
