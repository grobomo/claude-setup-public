# 0209: Watch group: the code name for the pod (#2850)
<!-- Index: 0209 Watch group name || code and file names for the pod watch -->
Topics: deploy-and-services

Status: accepted 2026-12-24 (code half of card BG, part of #1728). Words and docs follow in a sibling card.

## Context
"Pod" clashes with podman pods and means nothing to a new reader. The plan calls the set of nodes that watch each other a "watch group".

## Options
- Keep "pod" in code, rename only docs: two names for one thing.
- Rename everything and break nodes that already run old paths.
- Rename everything and keep one-line wrappers for old paths (chosen).

## Choice
Rename in code, tests and unit drafts. New names:
- Scripts: group-beat, check-group-peers, tools/create-group-beat-comments.
- Files: group-peers.example, group-beat and group-check .service/.timer .draft, github/group-watch.yml.template.
- Env: POD_* is now GROUP_* (GROUP_SELF, GROUP_PEERS, GROUP_MAIN, GROUP_QUORUM, GROUP_SSH, GROUP_BEAT, GROUP_GITHUB_BEAT, GROUP_WATCH_NOW).
- Data: dir group/ (was pod/), group-state/, group-view.json, alert keys group-down-NAME and group-all.
- Config: ~/.config/claude-setup/group-peers (was pod-peers).

Compat: pod-beat and check-pod-peers stay as wrappers that map POD_* to GROUP_* and exec the new script. channels.py does the same mapping and falls back to the old pod-peers file, so deadman-check and github-beat (unchanged paths) keep working. The peer key's forced command runs deadman-record, so installed keys do not break. The unit drafts are not installed, so they get no wrapper. Podman uses are untouched.

## Why
One name, no broken nodes. Wrappers can be deleted once no node uses an old name.

## Known cost
Beats written to the old pod/ dir are not read: a node needs one new beat (5 min) after the upgrade.
