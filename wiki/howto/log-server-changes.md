# Log a server change to the changelog repo (#294)
<!-- Index: Log a server change (changelog repo, one file per row) || (#294) -->

The server changelog lives in its own small private repo (one file per row), not in the private wiki. Why: the private wiki holds token and VPN notes and stays manager-only; workers only get this one repo. Plan step 7: [workers-do-all-work.md](../plans/workers-do-all-work.md), decision [0052](../decisions/0052-workers-have-full-control.md).

## One-time setup (the user, GitHub settings)

- Create a private repo `server-changelog` (empty, branch main).
- For each worker, create a fine-grained token: this repo only, permission Contents: read and write, nothing else, short expiry.
- Each worker saves its own token on its own account: `~/.config/claude-setup/changelog-token`, mode 600. `tools/check-file-modes` already covers that folder (it flags and fixes wide modes).
- Each worker clones the repo once with `git clone` (the token is used through GIT_ASKPASS, so the remote URL has no secret).

## Each change

    L=tools/log-server-change
    $L --repo CLONE --who claude3 \
      --what "Install tmux" \
      --evidence "rpm -q tmux" \
      --in-script yes

`--in-script` is `yes`, `planned:URL` or `no:REASON` (a row is done only when it says one of these). The tool writes `rows/UTC-WHO-SLUG.md`, commits, and pushes; on a stale clone it rebases once (new files never conflict).

## Check it worked

`bash tests/test_log_server_change.sh` (local bare repo, no network). The real token path cannot be tested without a token: after setup, run one row and look for it on GitHub.

## Limits

- Token is read from a file, passed to git via a temp askpass script (mode 700, deleted after), never in argv. The tool refuses a token file with group/other bits.
- A leaked worker token can only add or change files in this one repo.
