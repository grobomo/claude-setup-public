# monitoring/repo-fingerprints

Watches the account's old repos (the ones Claude does not own)
without re-scanning them. Once a day it takes each repo's
fingerprint: sha256 of its sorted "ref sha" lines (every branch
and tag), read from the GitHub API, no clone. Any push, new
branch, deleted tag or force-push changes the fingerprint.

- No change: silent.
- A repo changed, appeared or went away: one P1 card on the
  board ("Investigate: old repo changed"). A lasting change
  opens one card, not one a day.

Old repos are not expected to change, so a change means:
find out who pushed and what, check for signs of compromise,
then accept it with `--init`.
Why: issue #205 (the user asked for hashes and an archive list
instead of leak-scanning old repos).

## Parts

- `check-repo-fingerprints.py`: takes and compares the fingerprints.
- `install-repo-fingerprints.sh`: sets up the baseline and the timer.
- `tests/`: the fingerprint check test.

## First time

    sh install-repo-fingerprints.sh \
      OWNER ~/PRIVATE/archive.md

The baseline file lists repo names, so it belongs in a
PRIVATE place (here: the private wiki). Repos in
wiki/inventory/projects.md (Claude's own) are skipped: they
get the full leak scan instead.

## By hand

    P=check-repo-fingerprints.py
    W=../../../wiki
    X=$W/inventory/projects.md
    python3 -I $P OWNER BASE.md \
      --exclude $X

Exit 0 no change, 1 change (listed), 2 error.
After an investigation, accept the new state:

    python3 -I $P OWNER BASE.md \
      --exclude $X --init

## Limits

- Sees refs only. A change to settings, issues, collaborators
  or deploy keys does not change the fingerprint.
- Needs gh with read access to every repo (private ones too).

## Test

    cd tests
    sh test_check_repo_fingerprints.sh

Master log (#2976): each check writes a level 0 `check.done` line (repo count), a level 2 `repo.mismatch` line per changed, new or gone repo, and a level 2 `check.failed` line on exit 2. Best effort: a broken `tools/master-log` never changes the exit code.
