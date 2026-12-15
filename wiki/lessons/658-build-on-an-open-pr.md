# Lesson: when the card waits on an open PR, build on its branch and rebase onto main when it lands (#658)

Card #658 needed `wiki/ux-check-inventory.md`, which only existed in the open PR of #647. Waiting idle wastes the worker; opening a PR from the #647 branch against main would show both changes in one diff. What worked: fetch the PR head (`git fetch origin pull/N/head:prN`), branch from it, do the work and test it, then `git rebase --onto origin/main prN` once the PR is merged, so the new PR holds only its own commit.

Check: `git log --oneline origin/main..HEAD` lists only your own commits before you open the PR.
