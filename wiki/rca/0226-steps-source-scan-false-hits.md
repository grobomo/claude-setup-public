# RCA: the steps source scan flagged code words on main, so PRs stayed red (#4895)
<!-- Index: RCA: steps source scan false hits || #4895, part of #1728 -->

Found: 2027-01-01, card #4895 (P0 #4658). Part of #1728.

## Symptom
PR 4285 used all 5 fix runs on 4 auto-review fixes "<file>: has a secret or home-path shape" for a Containerfile, fake_console.py, credential_intake.py and sign_in.py. None was in the PR diff.

## 5 whys
1. Why did the fixes loop? The reviewer reported them on every review and no worker edit could clear them.
2. Why not clearable? root_findings (#4369) scans each gsu-file source named by a touched .steps file, and those files were already on main, pinned by hash.
3. Why did they hit? The scan used the notes regex SECRET, which matches code words ("password =", "secret:", "/home/"), normal in code.
4. Why the notes regex for code? One helper scanned steps files and sources alike; no test had a pinned source with code words.
5. Why 5 runs burned? The fix cap counts runs, not whether the finding is in the diff, and a finding outside the diff was not recognised as unfixable.

## Fix
A pinned source (its sha256 already equals the pin) is scanned with SECRET_VALUE: literal token, key and private-key values only. The steps file keeps the full regex. IPs are still checked in both. Test: tests/test_review_worker_pr_source_scan.sh; mutation (scan back to SECRET) is caught.

## Options not taken
- Reviewed allow marker: another thing to forge and maintain.
- Skip sources already on main: a steps file may pin a new hash of a main file; content still deserves the literal-secret check.

## Left open
The fix cap still counts out-of-diff findings; a separate card if it recurs.

## System that prevents it
Enforced by: tests/test_review_worker_pr_source_scan.sh (a pinned source with code words must be approved; a literal token or key must be refused)
Proof signal: auto-review fixes naming a file outside the PR diff: 0 per week
