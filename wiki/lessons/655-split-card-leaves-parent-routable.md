# Lesson: splitting a card into sub-cards must also stop the parent from being routed (#655)

On 2026-12-15 a card was split into phase cards ("(part of #N)") but the parent kept its worker-ok label. Its Plan listed every phase, so the router gave the parent to a worker, who built phase C while the phase C card built the same check. The two PRs conflicted on every file and one full worker run was wasted. A rule held only in the manager's memory ("remove worker-ok when you split") failed once; the fix is in the tools.

What fixed it, in two places so one slip is not enough:
- The router (`tools/route-cards-to-workers`) skips a card while an OPEN card has "(part of #N)" in its title, and logs "parent of open sub-cards". When the sub-cards close, the parent routes again by itself.
- `board add` with a "(part of #N)" title removes worker-ok from #N and posts one note there.

The title match must be on the whole number: the pattern ends at the closing bracket, so a sub-card of #636 never holds #63.

Check: when a rule says "remember to do X after Y", ask whether the tool that does Y can do X, and test both the skip and the release (all sub-cards closed).
