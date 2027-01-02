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
A pinned source the PR does not touch (so it is already on main) is scanned with SECRET_VALUE: the same value shapes as SECRET, without the word (password =) and path (/home/) checks. A pinned source the PR adds or changes, and the steps file, keep the full SECRET regex, so a PR cannot smuggle new code words or paths in. IPs are checked everywhere. Test: tests/test_review_worker_pr_source_scan.sh; mutation (scan back to SECRET) is caught.

## Options not taken
- Reviewed allow marker: another thing to forge and maintain.
- Skip sources already on main: a steps file may pin a new hash of a main file; content still deserves the value check, so the value shapes stay as strong as SECRET.
- Loosen every pinned source (first version, refused by the self-change review): a PR could pin a new file with home paths; now only untouched sources are loosened.

## Left open
The fix cap still counts out-of-diff findings; a separate card if it recurs.

## System that prevents it
Enforced by: tests/test_review_worker_pr_source_scan.sh (an untouched pinned source with code words is approved; the same words in a changed source, a short sk- key, a token or a key are refused)
Proof signal: auto-review fixes naming a file outside the PR diff: 0 per week
