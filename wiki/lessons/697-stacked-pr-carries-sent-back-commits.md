# Lesson: a stacked PR carries the commits you sent back

PR 483 (#697) was built on the branch of PR 479 (#693). I had sent 479 back for a trust gap (tar and its checksum side by side in world-writable /var/tmp). I reviewed 483 as "the setup step" and approved it; it merged with 479's flaw inside (2026-12-15).

- Before approving, list the PR's commits (`gh pr view N --json commits`). A commit from another open PR means: review that PR's open findings too.
- Check the full diff against main, not only what the title says.
- A checksum stored next to the file in a shared dir proves nothing: check who owns the dir and the files.
