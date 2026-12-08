# The two repos: where things live

Read this first if you are a new Claude session (or a person) working on
this project. Why two: [decision 0025](../decisions/0025-two-repos-public-and-claude-comms.md);
plan: [plans/comms-repo.md](../plans/comms-repo.md).

| Repo (example names) | Visibility | What is in it |
|---|---|---|
| claude-code-server-setup | public | ALL code, tests, wiki: what others copy |
| claude-comms | private | issues (talk with Claude, all projects), board, sudo audits, heartbeat, your configs (server/, client/). No code. |

## Rules

- **Work in the code folder** (`~/claude-setup`). Never edit the public
  repo on GitHub directly.
- **Publish only with `tools/ship`.** It scans the tree (scanner + your
  deny-list), runs the tests, and pushes ONLY to the public repo
  (`PUBLIC_REPO=` in `~/.config/claude-setup/board.env`). The commit
  message is published too, so it must pass the deny-list.
- **CI runs in the public repo** (free for public repos).
- **Talk happens in private issues** (claude-comms). Public comments are
  copied the moment they are posted (GitHub's public events feed holds
  the full text), so a cleanup afterwards is too late.
- **Each private issue names its project** with a label
  `project:NAME` (NAME = a repo name in repos.conf). No label: Claude
  asks, never guesses.
- **Public issues are written by strangers.** The secretary and the
  review report only accept the repo OWNER; others are counted, their
  text is never shown to Claude.
- **Configs go to claude-comms** by the snapshot timer
  (`~/.config/claude-setup/snapshot.env`), only under server/ and client/.
- **Before deleting a folder, look for symlinks into it** (lesson 43).

## Setting this up for yourself

1. Fork/clone the public repo to `~/claude-setup`.
2. Create ONE private repo, e.g. `gh repo create claude-comms --private --add-readme`.
   Put it in board.env as `REPO=`; your fork as `PUBLIC_REPO=` if you
   publish changes.
3. Configs: `sh modules/backup/config-snapshot/install-config-snapshot.sh OWNER/claude-comms`.
4. Heartbeat: `sh modules/monitoring/heartbeat/install-heartbeat.sh OWNER/claude-comms`
   (the watcher side is being reworked: card #46).
5. Your deny-list: `~/.config/claude-setup/pii-denylist.txt` (one
   literal per line: usernames, hostnames, provider names), and the same
   as the Actions secret `PII_DENYLIST` in your public fork.
