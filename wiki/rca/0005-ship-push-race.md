# 0005: ship pushed a tree it never checked
<!-- Index: RCA 0005: ship pushed a tree it never checked -->

Found: 2026-12-10 CST, by CI (check-wiki-links on
the public repo: 2 broken links in commit 9f05056).

## Symptom
Commit 9f05056 held a wiki page that linked to
wiki/howto/status-line.md, but that page was not in
the commit. It was written while ship was running.

## Timeline
- 22:2x CST: ship started (plan, scan, tests).
- During the tests: new files and edits were made in
  the live tree for the next task.
- The guard re-checked the tree, then push-folder
  walked the folder again on its own and uploaded it.
- CI failed on the broken links; ship 2 (72a4410)
  added the missing files, CI green.

## Cause chain (5 whys)
1. Why a broken link? An edited page went out, the
   page it links to did not.
2. Why did an unchecked edit go out? push-folder
   re-reads the live folder after the guard ran.
3. Why two reads? The guard (lesson 55) compared
   hashes, but handed the push a folder path, not
   the checked bytes.
4. Why not caught by tests? The fake push never
   read the folder, so a re-read was invisible.
5. Why was the tree edited during a ship? Long
   ships (minutes of tests + CI) invite parallel
   work; the rule "no edits while a ship runs" is
   a habit, not a gate.

## Fix
tools/ship hashes each file and copies the SAME
bytes into a private temp snapshot, compares that
with the plan, and pushes the snapshot. Live edits
after that point cannot reach the commit. The
snapshot is removed afterwards.

## Prevention
- Done: tests S1-S3 in tests/test_ship.sh (fake
  push edits the live tree mid-push, checks the
  upload). Mutation: pushing ROOT again fails S1-S3.
- Done: lesson "guard and act on one snapshot".
- Rule kept: no edits in the live tree while a ship
  runs; now a mistake there costs nothing.
