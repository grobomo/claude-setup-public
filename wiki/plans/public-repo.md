# Plan: a public copy of this project (three-repo workflow)
<!-- Index: Public copy + three-repo workflow || (#64) -->

Date: 2026-12-07. Status: done 2026-12-07 (this public repo exists; approved on #64; decisions 0025, 0026, howto three-repos.md).

## Why a NEW repo instead of publishing this one
GitHub's docs: after a history rewrite and force-push, old commits "may
still be accessible ... directly via their commit hashes in cached views
on GitHub" until GitHub Support purges them
(https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/removing-sensitive-data-from-a-repository).
This repo's history holds the server username and the hosting provider's
name in old file versions, and its issue comments link many commit
hashes. A fresh repo never held them.

## The three repos
| Repo | Visibility | Holds | Who writes |
|---|---|---|---|
| claude-code-server-setup | public | the code, wiki, tests (scanned) | tools/ship |
| claude-setup (this one) | private | the same code + issues, board, sudo audits, heartbeat | Claude, user |
| claude-setup-personal | private | server/ and client/ config snapshots | snapshot timer |

Someone copying the project: fork/clone the public repo, create their
own private personal repo, run the installers (README "Start here").

## Steps
1. Create the public repo (empty, README only).
2. First push: today's tree, scanned (scanner + deny-list, 0 findings
   required), WITHOUT .github/workflows/check-heartbeat.yml (it reads
   the private heartbeat issue).
3. tools/ship: after the private push, push the same tree to the public
   repo (SHIP_PUBLIC_REPO in ~/.config/claude-setup/board.env) and
   wait for CI there. Private repo: only check-heartbeat stays enabled.
4. CI privacy scan in the public repo needs the deny-list as a secret
   (PII_DENYLIST), like here. Ask the user first (secrets).
5. Docs: README "Start here" for newcomers; wiki/howto/three-repos.md
   for future Claudes (where what lives, how ship publishes, where
   issues go).

## Not public, ever
Issues, board, sudo audits, heartbeat, personal configs, this repo's
git history.
