# Lesson: 716: every merge path must move the card

Two ways to merge existed: the router (merges, then `board verify`) and a hand `gh pr merge` (merges only). Cards of hand-merged PRs stayed Queued and a worker was about to redo them.

**Lesson:** when one path does "merge + follow-up" and another does only "merge", make the second path impossible to take raw. A hook that denies the raw command and names a tool that does both beats a rule in a note.

**Lesson:** a tool and its guard should share one check function (the tool imports the guard), so the rules cannot drift. Test the guard and the tool separately, then break each on purpose.
