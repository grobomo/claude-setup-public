# Plan: positive signals for pain sensors (#2953)
<!-- Index: Pain positive signals plan (#2953) || plan, part of #1728, no code yet -->

Part of #1728 (card CO). Decision: wiki/decisions/0212-pain-positive-signals.md. No code in this card; each build step below is its own later card.

## Problem
Every pain sensor today is one-sided: it raises pain or stays silent. Silence means three different things: healthy, broken, or not run. A reader cannot tell a sensor that checked and found 40% headroom from a sensor whose input file is empty. Worse, an agent judged only by "no pain" is rewarded for silencing sensors, not for fixing things (specification gaming, Sources 1 and 2).

## Design
1. Signed readings. Sensors stay read-only (phase 3 contract). A main-user writer, run from the same pain-restarts tick as tools/fill-pain-inputs, runs each sensor read-only on fresh inputs and stores a reading in a rewards store owned by the main user (path fixed in build step 1, never in the responder's state dir). Each reading next to its verdict: `{sensor, value, limit, margin, unit, checked_at}`. margin = distance to pain, signed: positive is headroom, zero or negative is pain. Example: resource-oom with 35% MemAvailable and PAIN_MEM_MIN_PCT 8 gives margin +27. limit is the value the sensor actually used (its default or PAIN_* env). Sensors with no numeric margin (bad-post, producer-heartbeat, state-mismatch) write margin null and only the verdict; time sensors (past-due) use minutes to the deadline; ratio sensors (data-wiped) use the ratio minus its limit. The pain decision itself does not change: same threshold, same case.
2. Verified-good events. A "good" event is written only by code that checked a fact, never by an agent saying it did well. Examples: a PR merged with all checks green (route-merge-green-prs already logs card.merged), a case closed AND its sensor read clean on the next run, a worker PR merged with no fix run. Each event names the check and its evidence (run id, sha, log line), like the claim gate (lesson 1728). Events count once per distinct fact (one per card, not per PR, so splitting work earns nothing), only on fresh inputs, with a per-day cap in reports.
3. Streaks. Per sensor: count of consecutive clean runs, and time since last pain. A streak only counts runs whose inputs were fresh (heartbeat, phase 3 step 7); a stale input breaks the streak instead of extending it. So a dead producer cannot look healthy.
4. Adaptation for noise only. Every sensor gets a tag in modules/pain catalog.json. A sensor tagged `noise` (for example worker-pr-stale, idle-with-work) may move its limit within fixed bounds set in its config, based on its own reading history, and every move is logged. A sensor tagged `safety` (data-wiped, resource-oom, main-red, guard-refused, unchecked-push, unsaved-work, worker-unsaved, verdict-invalid, producer-heartbeat, master-log-health) never adapts: its limit changes only by a reviewed PR. Default for a new sensor: safety.

## Rule: rewards never lower or hide pain
- A good event, streak or margin never closes, mutes, delays or down-ranks a pain case, and never changes a limit (noise adaptation uses reading history only, never rewards).
- Rewards feed only reports (digest, app) and ordering (which card next), never the pain path. They never skip or relax a review, merge or guard gate.
- Code check: the responder, sensors, merge and guard tools must not read the rewards store. A test will grep for it (build step 5).

## Build steps (later cards)
1. Rewards store path + reading schema + the main-user writer that runs sensors read-only each tick (so non-detector sensors get regular runs, not only in verify.py); resource-oom first (one sensor, tests incl. a mutation that flips the sign).
2. Readings for the other sensors, with the margin rule per kind above; tags for every sensor in catalog.json.
3. Good events: master-log lines `good.*` from existing code checks (merge, case closed + clean rerun).
4. Streaks, computed from readings + heartbeat; stale input breaks a streak (test).
5. Separation test: responder and sensors never import or read the rewards store.
6. Noise adaptation: bounds in catalog.json, log line per move; safety sensors refuse it; mutation test that a move past the bound is refused.
7. Report + docs: modules/pain/README.md parts lines, inventory rows if any; margins and streaks in the digest/app (read wiki/ux-principles.md first).

## Risks
- Rewards become a new target to game: mitigated by code-only events and the separation rule.
- Adaptation drifts a limit until real pain is hidden: bounded, logged, and never for safety sensors.
- Schema churn: start with one sensor.
- Forged inputs: the main user can write inputs (accepted in phase 3), so it can also forge readings; rewards are reports only, so a forgery cannot hide pain.

## Review
A fresh subagent reviewed the first draft (8 findings, listed in the PR for #2953); all were folded in above except Reddit, which waits on the broker.

## Sources
1. DeepMind, "Specification gaming: the flip side of AI ingenuity" (2020): satisfying the literal objective without the intended outcome. https://deepmind.google/discover/blog/specification-gaming-the-flip-side-of-ai-ingenuity/
2. Amodei et al., "Concrete Problems in AI Safety" (2016), reward hacking as an accident risk. https://arxiv.org/abs/1606.06565
3. Google SRE book, "Monitoring Distributed Systems": alert on symptoms, warn before saturation (a margin), avoid "magic" learned thresholds. https://sre.google/sre-book/monitoring-distributed-systems/
4. Google SRE workbook, "Alerting on SLOs": burn rate as margin to an error budget; apply alert parameters uniformly rather than per-service tuning. https://sre.google/workbook/alerting-on-slos/
5. Google SRE book, "Embracing Risk": error budget = allowed unreliability, a positive quantity. https://sre.google/sre-book/embracing-risk/
6. Prior art (rule 7 "github" search): dead man's switch / heartbeat monitors such as adamdecaf/deadcheck and zerobuzz/vigilance: silence is treated as failure, the same idea as step 3. None fits our sensor files; no install planned.
7. Reddit: asked via broker (see PR).
