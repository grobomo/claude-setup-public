# The three repos: where things live
<!-- Index: The three repos: where things live || read first: setup public, setup private, comms -->

Read this first if you are a new Claude session (or a person) working on
this project. Why: [decision 0026](../decisions/0026-three-repos-public-private-comms.md);
plan: [plans/three-repos.md](../plans/three-repos.md).

| Repo (example names) | Visibility | What is in it |
|---|---|---|
| claude-setup-public | public | ALL code, tests, wiki; CI; heartbeat check + heartbeat issue |
| claude-setup-private | private | your configs (server/, client/); sudo-window audit issues |
| claude-comms | private | talk with Claude (issues, any project), the todo board |

## Rules

- **Work in the code folder** (`~/claude-setup`). Never edit the public
  repo on GitHub directly.
- **Publish only by pull request** to the public repo (tools/ship is retired, decision 0056). CI scans for private data and runs the tests; run `tools/run-local-tests` first (a git pre-push hook in `.githooks/` now does it on every push, #1106, decision 0102; turn it on once per clone with `tools/enable-pre-push-hook`; emergency bypass `git push --no-verify`). The hook also refuses a push that adds or changes a `tests/*.sh` without the hermetic header line (`tests/lib/hermetic-header.sh`; the allow-list is `tests/hermetic-header-allowlist.txt`; #4199, RCA 0071). The commit message is published too, so it must pass the deny-list.
- **CI runs in the public repo** (free for public repos), including the
  heartbeat check (the dead man's switch).
- **Talk happens in private issues** (claude-comms). Public comments are
  copied the moment they are posted (GitHub's public events feed holds
  the full text), so a cleanup afterwards is too late.
- **Each claude-comms issue names its project** with a label
  `project:NAME` (NAME = a repo name in repos.conf). No label: Claude
  asks, never guesses.
- **Public issues are written by strangers.** The secretary, the review
  report and the heartbeat check accept only the repo OWNER; others are
  counted, their text never shown to Claude.
- **Configs go to claude-setup-private** by the snapshot timer
  (`~/.config/claude-setup/snapshot.env`), only under server/ and client/.
- **Before deleting a folder, look for symlinks into it** (lesson 43).

## Setting this up for yourself

1. Fork the public repo; clone your fork to `~/claude-setup`.
2. Create two private repos, e.g.
   `gh repo create claude-setup-private --private --add-readme` and
   `gh repo create claude-comms --private --add-readme`.
   In `~/.config/claude-setup/board.env`: `REPO=OWNER/claude-comms`,
   `PUBLIC_REPO=OWNER/<your fork>` (if you publish changes).
   Several Claudes (other users): `CLAUDE_STATUS_DIRS=DIR:DIR`, each
   user's `~/.local/state/claude-setup/status`. The board's Now column
   follows their task lines too (#219).
3. Configs: `sh modules/backup/config-snapshot/install-config-snapshot.sh OWNER/claude-setup-private`.
4. Heartbeat: in your fork's Actions tab enable workflows (forks start
   with scheduled workflows off), then
   `sh modules/monitoring/heartbeat/install-heartbeat.sh OWNER/<your fork>`.
5. Sudo audits (if you use the gsu runs):
   `sh modules/claude/gsu-run/install-sudo-audit-github-record.sh OWNER/claude-setup-private`.
6. Your deny-list: `~/.config/claude-setup/pii-denylist.txt` (one
   literal per line: usernames, hostnames, provider names), and the same
   as the Actions secret `PII_DENYLIST` in your public fork.
