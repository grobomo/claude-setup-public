# 0222: The pain scorer runs as its own locked user, outside the agents' reach (#3065)
<!-- Index: 0222 Pain outside scorer: own system user, GitHub counts, off-box hash chain || proposed, supersedes the store path of 0212 -->
Topics: security deploy-and-services workers

Status: proposed, 2026-12-25 (planner draft FE, part of #1728). Plan: wiki/plans/pain-outside-scorer.md. Supersedes only the line of 0212 that says the rewards store is owned by the main user; the rest of 0212 stands. Every root step is for the user to approve (0069); none is run by this card.

## Context
0212 keeps rewards on a path of its own, owned by the main user. The agents we score run as the main user, so they can write the score, edit its code, or read held-out answers. A score the scored party controls proves nothing.

## Options
1. Keep the store under the main user; rely on the grep test that sensors and the responder never read it. Rejected: it stops accidents, not an agent that writes the file.
2. A scorer that runs as its own locked system user, with counts taken from GitHub, a second score on the VPS, an append-only hash chain copied off the box, a canary, held-out scenarios, several scores and a user spot check. Chosen.
3. Score only on the VPS. Rejected: one host and one token is a single point of failure, and the box still needs a local view for the app.
4. Skip scoring; use only the pain sensors. Rejected: it leaves the "silence is health" problem of 0212.

## Choice
Option 2, in the layers listed in the plan. The published view is /run/pain-rewards: owner `pain-scorer`, group `pain-rewards`, mode 2750, written only by pain-scorer, readable only by the group (the report reader and the user, not the main user or workers, not the responder, sensors, merge or guard). The durable state is /var/lib/pain-scorer (mode 0700). Both are created by modules/pain/install-pain-scorer.sh through sysusers.d and tmpfiles.d (`d /run/pain-rewards 2750`, not `RuntimeDirectory=` in the unit) (the pattern of 0187), run as root once the user approves.

## Why
- Separate uid is the only boundary an agent on the main user cannot cross without root.
- GitHub counts and the VPS copy are facts the agents cannot rewrite from this box; the chain makes any edit of history visible.
- Several scores and a human spot check answer Goodhart's law: no single number to push.
- Hiding the live score from the scored party removes the cheap way to steer by it.

## Cost
- A new privileged service, a read-only GitHub token (a secret the user makes), a VPS account, an auditd rule, and a weekly chore for the user. Each root step is listed with its undo in the plan and is marked "needs approval".
- The scorer and its installer are new code to review; the plan splits the build into ten build cards.
