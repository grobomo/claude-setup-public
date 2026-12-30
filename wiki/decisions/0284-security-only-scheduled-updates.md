# 0284: security-only scheduled updates (proposed)
<!-- Index: Decision 0284: security-only scheduled updates (proposed) || dnf-automatic upgrade_type=security without auto-reboot vs manual runs -->
Topics: security deploy-and-services

Status: proposed (a root change; nothing is installed by this record). Card #4087, RCA 0048.

## Context
Security notices sat for 3 weeks (RCA 0048). Today updates run only when the manager asks for a tap-approved run of the maintenance runner (job updates). A kernel update needs a reboot, which stops every Claude.

## Options
1. Manual runs only (today). Every change is reviewed and tapped. Cost: it depends on someone noticing; it failed for 3 weeks.
2. dnf-automatic with `upgrade_type = security`, `apply_updates = yes`, no automatic reboot (a timer, e.g. nightly). Security fixes arrive within a day; no surprise downtime. Cost: unreviewed root change to packages; a bad update can break services until the next look; the kernel stays old until a reboot, so a reboot alarm is still needed.
3. Option 2 in download-only mode (`download_updates = yes`, `apply_updates = no`), then the tap applies. Cheap to stage, but the tap is still the bottleneck.

## Choice (proposed)
Option 2 plus an alarm "newer kernel installed, not running for N days" that opens a card for the tap-approved reboot (the existing runner flow). Reasons: the failure was a missing trigger, not a missing review; security-only keeps the change set small; reboots stay approved.

## To decide
The user or manager accepts, then a separate card installs the dnf-automatic config as a pinned root step. Until then nothing changes.
