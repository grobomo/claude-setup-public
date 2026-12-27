# 0225 Pain restarts run as a fast-lane clock job from the repo tree (#3089)
<!-- Index: 0225 pain-restarts clock job || proposed, worker -->
Topics: deploy-and-services

Status: accepted 2026-12-26 (#3402 backlog sweep: main implements it, modules/clock/user-jobs-fast.d/pain-restarts:4); was proposed 2026-12-25. Part of #1728 (card #3089). Builds on 0203 (launcher pattern).

## Context
The pain-restarts service draft ran its steps from /opt/claude-setup, where the files are missing, and no unit ran them. The steps (apply_restarts.py, fill-pain-inputs, run-pain-detectors, write-pain-readings) must run as the main user: gh and `systemctl --user` stay with that user.

## Options
1. Copy the files to /opt as root: a root step per change, and the copy drifts from the repo.
2. A user unit and timer on the home tree: needs an install script, a reload on change, and one more timer to retire in the cutover (#1728).
3. A fast-lane clock job (chosen): a 10 s launcher starts a transient user unit with RuntimeMaxSec 280 that runs the job with --pass. Same pattern as secretary (0203).

## Choice
Option 3. Job `pain-restarts`, every 1 min. Unit `pain-restarts-pass` active -> one skip line, exit 0. The pass runs the four steps in order; a failing step writes one stderr line and the next still runs; the pass exits non-zero if any failed. Paths are built with `$(cd ... && pwd)` from the repo tree.

## Why
Runs from the repo, so there is nothing to install or keep in sync, and no new timer. The two drafts, the install script and its test are deleted. "Retired timer" rules do not apply: pain-restarts is not in wiki/inventory/timers.tsv, and no user timer was ever installed, so no retired-units.d file is needed.
