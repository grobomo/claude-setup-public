# Lesson: a PR send-back needs the manager marker

On PR 271 (#468) I posted two fixes as a plain comment. `route-prs` only counts a change request with `<!-- manager: changes -->` (or a "Manager review" / "Review: changes" start). The router saw no ask, CI went green, and the merge sweep merged the PR with the bug still in it. The fix came as a follow-up PR (273).

- Every send-back comment ends with `<!-- manager: changes -->`.
- Check it worked: the next `tools/route-cards-to-workers` run says "PR needs a fix -> fix run".
