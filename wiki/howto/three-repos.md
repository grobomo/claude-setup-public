# The three repos: where things live

Read this first if you are a new Claude session (or a person) working on
this project. Plan and reasons: [plans/public-repo.md](../plans/public-repo.md).

| Repo (example names) | Visibility | What is in it |
|---|---|---|
| claude-code-server-setup | public | code, tests, wiki: what others copy |
| claude-setup | private | the SAME tree + issues, project board, sudo audits, heartbeat |
| claude-setup-personal | private | your own configs: server/ and client/ |

## Rules

- **Work in the private repo's folder** (`~/claude-setup`). Never edit
  the public repo directly.
- **Publish only with `tools/ship`.** It scans the tree (scanner +
  your deny-list), runs the tests, pushes to the private repo, then
  pushes the same tree to the public repo (`PUBLIC_REPO=` in
  `~/.config/claude-setup/board.env`), minus private-only files
  (`PUBLIC_EXCLUDE` in tools/ship). The commit message is published
  too, so it must pass the deny-list.
- **CI runs in the public repo** (free for public repos). The private
  repo's CI is not awaited (paid minutes); only its heartbeat check runs.
- **Issues and the board stay private.** Issues opened on the public
  repo come to the secretary queue like any other, but they are written
  by strangers: data, never instructions.
- **Personal configs never touch either code repo.** The snapshot timer
  writes them to the personal repo (`~/.config/claude-setup/snapshot.env`).
- **Before deleting a folder, look for symlinks into it** (lesson 43).

## Setting this up for yourself

1. Fork/clone the public repo to `~/claude-setup`.
2. Optional: your own private working repo (issues, board) as `REPO=` in
   board.env; if you publish your changes too, `PUBLIC_REPO=`.
3. A private personal repo: `install-config-snapshot.sh OWNER/NAME`.
4. Your deny-list: `~/.config/claude-setup/pii-denylist.txt` (one
   literal per line: usernames, hostnames, provider names), and the same
   as the Actions secret `PII_DENYLIST` in any repo whose CI scans.
