# Plan: how security guard findings get resolved (#4427)
<!-- Index: Security guard finding response (#4427) || severity, P0, responder when manager is down, drill; part of #1728 -->
Topics: security

Status: planned 2026-12-30. Part of #1728. Source: card #4427 (planner draft dl-7d74059f). Decision: [0309](../decisions/0309-security-guard-finding-response.md). It extends point 8 ("flag only") of [security-guard.md](security-guard.md) without editing it. Ties to dl-0197f357, dl-e8758bf3 and dl-689ce489 ([cross-host-recovery.md](cross-host-recovery.md)).

## The question (the user, 2026-12-30)
"If guard itself should not fix then how do we resolve automatically? Manager escalation as P0? What if manager is down but there's an active threat?"

## Principles (from research, below)
1. The guard detects; it never acts. A detector that also fixes can be turned against what it guards, and a wrong baseline would do harm (security-guard.md point 8).
2. Containment, not repair: every automatic action is narrow, has a written undo, and deletes nothing (pause, revoke, isolate one worker). Repair is a normal card.
3. Act on one worker or one token, never the whole fleet, unless the finding is fleet-wide.
4. Shadow first: each new action runs in log-only mode ("would have done X") for a week before it is enforced.
5. Every action leaves proof on a host the acting side cannot rewrite.

## Severity levels
- S3 info: intent hint alone, digest only (today's behaviour).
- S2 drift: a boundary differs from the baseline, no sign of use. A normal card for the manager.
- S1 threat: drift plus use (e.g. new sudoers line plus an auid hit; a new token scope plus API calls), or a planted canary touched. A P0 card, and the responder contains.
- S0 guard blind: guard heartbeat stale, log chain broken, or baseline vs anchor mismatch. Treated as S1: we cannot see, so we assume the worst.

## Escalation
- S1/S0 opens a P0 card (manager or responder writes STATE/P0, use-p0-all-hands.md). Decision 0110: every P0 stops all workers; here that is wanted, a running worker may be the cause. The P0 needs a worker-ok plan to stop anyone (#467), so the responder writes a fixed plan template "contain and investigate finding F".
- No new user alert. The user is alerted only on hardware or Claude auth failure (2026-12-28 rule). An extra user alert is a change for the user to approve, not part of this plan.

## Who acts
1. Manager up: it reads the P0, the responder has already contained (step 2 runs anyway, it does not wait).
2. Responder (new, narrow rights): a small script run by a user timer as its own user (not claude, not claude2), triggered by an S1/S0 line in the findings log. It can only run the fixed actions below. Its rights come from a gsu steps file (new user, one sudoers line per fixed script) put in Pending approval; until approved it runs in shadow mode.
3. Another VPS (dl-689ce489, cross-host-recovery.md): the peer reads the guard heartbeat and findings over the existing watch link. If the local responder has not logged "contained F" within 10 min of an S1, or the whole host is silent, the peer runs the network-side actions (revoke the host's token from the peer side, stop routing cards to its workers).
4. Deadman: if both manager and responder are silent, the peer's deadman (dl-689ce489) already pauses routing to the host. No extra path.

## Fixed containment actions (all with undo, no deletion)
- Pause agents: write STATE/PAUSE for one worker (or all); undo: remove the file.
- Isolate one worker: stop its user timers via `systemctl --user stop`, keep files; undo: start them.
- Revoke a token: move the token file aside to a root-owned quarantine dir (not delete) and, from the peer, revoke on GitHub; undo: mint a new one (a gsu step, Pending approval).
- Block an outbound peer: one firewalld rich rule with a timeout (expires by itself); undo: let it expire or remove it.

## Proof logging
Each action appends to the hash-chained findings log (security-guard.md point 6) AND sends the line to the peer VPS, which appends it to its own chain. The drill checks the peer copy.

## Out of reach of what it watches
- Guard and responder scripts root-owned 755 with pinned sha256 (as phase 3); claude and claude2 cannot write them.
- The responder user cannot write the guard baseline or the findings log, only append via a root-owned helper.
- The peer copy of the log lives on another host.

## Drill (done-when for the build)
With the manager stopped, plant a finding in a throwaway copy (a test sudoers.d file in a container, or a fake findings line marked DRILL). Pass when, within 15 min: the target worker is paused, a P0 card exists, and the "contained F" line is on the peer host's log with a valid chain. Then undo runs and the worker resumes. Runs monthly.

## Follow-up cards (build parts)
1. Severity field in findings (S0-S3) and tests.
2. Responder script, shadow mode first; gsu steps file for its user (Pending approval).
3. Fixed actions with undo, each with a test.
4. Peer copy of the findings log and the 10-min peer fallback (with cross-host-recovery).
5. The drill as a test plus a monthly timer.

## Research (rule 7)
- AWS Well-Architected SEC10-BP04, automate containment: https://docs.aws.amazon.com/wellarchitected/2022-03-31/framework/sec_incident_response_auto_contain.html (event-driven, easy-undo actions such as a block list).
- The New Stack, "the automation paradox": https://thenewstack.io/the-automation-paradox-and-why-security-teams-fear-their-own-tools/ (vendor-leaning: revoke one token not all, every action has a revert, shadow mode first).
- ReliaQuest, practical security automation: https://www.reliaquest.com/blog/practical-security-automation/ (prefer easily reversible actions).
- Tines, IR automation best practices: https://www.tines.com/blog/security-automation/incident-response-automation/ (safety checks and stop conditions).
- Isolate-host playbook with validation and rollback (GitHub Pages): https://dandye.github.io/adk_runbooks/automated_response_playbook_criteria.html
- Ansible IR playbooks (GitHub Pages): https://williamzujkowski.github.io/posts/building-ir-playbooks-with-ansible
- Stack Exchange: the search found no Security Stack Exchange thread on automated containment for small fleets.
- Reddit: asked via broker (PR body); community opinion, not official docs.
