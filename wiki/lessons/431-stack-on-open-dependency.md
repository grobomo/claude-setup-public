# Lesson: a follow-up card whose base PR is still open goes on top of that PR's branch, and says so (#431)

Card #431 finished what PR 217 (#428) started, but PR 217 was not merged yet (a red wiki check). Branching from main would have meant re-doing #428's change (a sure conflict) or coding against a tag main does not have yet. Instead the branch starts from PR 217's head and the PR body says "merge after 217". Once 217 merges, GitHub shows only this card's commit. The same PR also folded the tag rule into one helper (`tag_as` in tools/secretary), so `say` and `done` cannot drift apart again: the reason the follow-up card existed at all. (Reminder notes later became the secretary's own `[L1 secretary]`, #421.)

Check: `git log --oneline origin/main..HEAD` lists the base PR's commit plus yours; when the base merges, it lists only yours.
