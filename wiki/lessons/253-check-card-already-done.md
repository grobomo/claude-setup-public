# Lesson: before building a card, check whether it already shipped (#253)

Card #253 asked for a pin button on the issue page. `git log -S'mpin'` showed commit 73681be had already added it, with tests that only grep the source text (PN10) and read the API (PN9). Building it again would have been wasted work.

What was still missing showed up only in the browser screenshot: the button was a ~10 px icon, below the 44 px tap-target rule (wiki/ux-principles.md, "Phone first"). A user who cannot see or hit a button reports it as missing. So the useful change was a real tap test plus the size fix, not a new feature.

How: search history for the card number and the element (`git log --oneline -S'NAME'`, `grep -rn '#CARD'`), then look at it the way the user does (screenshot at phone size) before deciding what "done" means.

When the browser test cannot run locally (no Chrome here; decision 0034 keeps Playwright in CI), prove the mutation in CI: push a commit named MUTANT with the break, watch the job fail with the expected FAIL lines, then `git revert` it. The PR history keeps the evidence.

Check: PR for #253: mutant run fails with both "#253" FAIL lines; the reverted head passes.
