# 0186: Pain inputs and outbox live in a /run dir of the main user (#2303)
<!-- Index: 0186 Pain inputs dir: /run/pain-inputs, main user writes, group pain-inputs reads || accepted -->
Topics: deploy-and-services workers

Status: accepted, 2026-12-22. Part of #1728 Phase 3 step 6. Follows 0185. Plan: wiki/plans/rebuild-phase-3-sensor-inputs.md.

## Context
The main user's pain-restarts unit writes sensor inputs and request files (outbox). The responder is a DynamicUser and must read them, but must not write the inputs. The plan left the paths open.

## Options
1. Under the responder's state dir. Rejected: the main user cannot write there.
2. Under the main user's home. Rejected: DynamicUser cannot traverse a home dir; opening it widens access.
3. World-readable /tmp. Rejected: any user could plant inputs.
4. /run/pain-inputs owned by the main user, group `pain-inputs`, mode 2750; the responder unit adds SupplementaryGroups=pain-inputs. Chosen.

## Choice
- Inputs: /run/pain-inputs (env PAIN_INPUTS_DIR). Outbox: /run/pain-inputs/outbox (env PAIN_OUTBOX_DIR).
- Owner the main user, group `pain-inputs` (a fixed system group), mode 2750 (setgid, so new files keep the group). The producer writes files 0644 inside, which the group can read through the dir.
- Created at boot by tmpfiles.d. Draft line (/etc/tmpfiles.d/pain-inputs.conf; replace USER):

```
g pain-inputs - -
d /run/pain-inputs 2750 USER pain-inputs -
d /run/pain-inputs/outbox 2750 USER pain-inputs -
```

## Why
Least privilege: only the main user writes; the responder only reads. /run is cleared at reboot, which is right for inputs: a stale file after a reboot would hide a dead producer, and the heartbeat sensor (0185) sees the gap. No root is needed to run the unit, only a one-time install of the tmpfiles file.

## Cost
A root step to install the file and create the group. Until then the installer reports the dirs missing. The responder unit draft needs SupplementaryGroups=pain-inputs (a follow-up when it is installed).
