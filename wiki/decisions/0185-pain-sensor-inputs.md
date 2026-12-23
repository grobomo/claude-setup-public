# 0185: Pain sensor inputs come from one main-user producer (#2294)
<!-- Index: 0185 Pain sensor inputs: one main-user producer on the existing timer || accepted -->
Topics: deploy-and-services workers

Status: accepted, 2026-12-22. Part of #1728 Phase 3. Plan: wiki/plans/rebuild-phase-3-sensor-inputs.md.

## Context
18 sensors read PAIN_* input files. Most have no producer. The responder is a DynamicUser with no gh and no user bus, so it cannot make gh or board inputs. Sensors must stay read-only and offline. No new timer (0165).

## Options
1. Each sensor fetches its own data. Rejected: breaks read-only and offline, and the responder cannot run gh.
2. One producer script on the main user's existing pain-restarts timer writes all inputs; sensors read them. Chosen.
3. A new timer or long-lived service per input group. Rejected: more units (0165).
4. Hub proxy fetches for sensors. Rejected: same network path, new dependency.
5. Hub pushes inputs. Rejected: new network path and dependency for no gain.

## Choice
Option 2. Detector runs (PAIN_RAISE=1) use the same timer step, after filling, run as the main user.

## Why
Least privilege (gh stays with the main user), one place to test staleness, no new unit. A stale or missing file fails the sensor, so a dead producer shows as pain, not as healthy.

## Staleness and trust
Staleness is file mtime, checked in verify.py. The producer is a single point of failure and a privileged writer (it can feed false inputs): accepted; a heartbeat sensor covers a dead producer.

## Cost
The 1-min tick drives all producers: slow ones need per-input stamps. Raising from the main user needs the spool to be writable by it (build card 6 checks).
