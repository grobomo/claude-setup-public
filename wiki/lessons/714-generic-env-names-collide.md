# Lesson: a generic env name like REPO collides once a config file is sourced with set -a (#714)

`board.env` holds `REPO=` (the repo where cards live) and `PUBLIC_REPO=` (the repo where PRs live). The PR tools read `REPO` from the environment first, as a test override. That was fine until the manager ran `set -a; . board.env` to get the board settings: `set -a` exports every variable the file sets, so `REPO` now named the card repo, and `tools/approve-pr 479` asked GitHub for PR 479 in the wrong repo. The error said only "cannot read the head of PR 479", so the cause took a while to find.

Rules of thumb:
- Give an override variable a name that says what it is for (`PR_REPO`), not a short name another file already uses for something else.
- When a lookup fails, print what was looked up ("PR 479 in OWNER/REPO: Could not resolve"). One word of context turns a puzzle into an obvious fix.
- A tool that calls another tool should hand over the value it chose (the sweep exports `PR_REPO` to self-merge-pr), so both act on the same repo.

Check: `grep -rn 'environ.get("REPO")' tools/`: every hit that reads a PR number should use `PR_REPO` or `PUBLIC_REPO`. Some tools still read `REPO` first (see #714's PR for the list).
