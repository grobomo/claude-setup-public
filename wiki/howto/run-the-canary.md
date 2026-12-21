# How to run the canary probe
<!-- Index: How to run the canary probe || tools/canary, after each cut-over (#1896) -->

The canary checks the live reply path end to end (master plan 6.11, wiki/plans/rebuild-phase-5.md): post one comment with a unique token on a private test issue, then check that a reply naming the token came before its deadline. Run it after each cut-over.

First time (once per server):

```
tools/canary setup OWNER/REPO
```

The repo must be private (the tool refuses a public one). It finds the open issue with label `canary` or creates it, and writes the repo and number to `~/.config/claude-setup/canary.env` (untracked; no real names in the repo, rule 8).

Each run:

```
tools/canary post 15
tools/canary check
```

`check` exit codes: 0 reply in time, 1 late or no reply after the deadline, 2 not yet due (check again later), 3 no setup or nothing posted. The last post is in `canary-last.json` beside the env file. Output fits 38 columns.

Test: `bash tests/test_canary.sh` (fake gh, fake clock via `CANARY_NOW`).
