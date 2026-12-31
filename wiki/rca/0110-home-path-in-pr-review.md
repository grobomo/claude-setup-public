# RCA: approve-pr posted the home dir in public PR reviews (#4483)
<!-- Index: RCA 0110: home dir in public PR reviews || #4483, part of #1728 -->
Topics: security board-and-github

## Symptom
19 PR reviews on 13 PRs in 3650-3729 (first seen on PR 3718; the card counted 14) held absolute kept-output paths with the manager's home dir, e.g. `Evidence: /home/USER/.local/state/claude-setup/kept-output/...`. The wiki writing rules allow no home paths in public text.

## Cause chain (5 whys)
1. The review body held the home dir. Why: approve-pr copies REASON into the review word for word, and REASON ends with an "Evidence:" list.
2. Why absolute paths in Evidence: the evidence gate (tools/claim_gate.py) accepts a kept-output file by its path, and tools/keep-output prints the absolute path, so the manager pastes that.
3. Why no check stopped it: approve-pr posts with `gh pr review` directly, not through tools/secretary, so none of the secretary's post checks run on it.
4. Why the secretary would not have caught it either: its public-text check (no_private_words, #2138) matches deny-list words only; a home path is not on the list, and a user name alone is too common a word to list.
5. Why nothing noticed for days: no test or scan reads posted PR text for the home dir; the PII scan (tools/scan-for-private-data.py) reads the repo files, not GitHub comments.

## Why the system let it happen
Each poster owns its own checks, so a new poster that calls gh directly starts with none. The evidence format pulls toward absolute paths, and the public-text rule was enforced only in one place, for one kind of leak.

## Fix
- tools/public_text.py: one helper. `tilde(text)` writes the home dir as `~` (whole path part only: `/home/user2` is not `/home/user`); `holds_home(text)` is the check.
- tools/approve-pr: the gate still reads the real REASON; the posted review is `tilde(body)`, and a body that still holds the home dir is refused (exit 2, nothing written).
- tools/secretary say and done: the same rewrite and refusal for every repo but the board repo (the posts that echo Evidence lines in public).
- tools/fix-home-paths-in-pr-reviews: edits past review bodies (run once on 3650-3729).
- Test: tests/test_approve_pr_home_path.sh; dropping the rewrite fails it.

## Open
Comments posted by other tools straight through `gh pr comment` (not the secretary) are not covered; hand-merge-pr's Evidence is `OWNER/REPO#N` only. Old issue comments are not swept, only PR reviews.
