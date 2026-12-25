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

## Prediction step (#3064)
<!-- no code in this card; each build step below is its own later card -->
Decision: wiki/decisions/0221-pain-predicted-rewards.md (extends 0212, which stays unedited). A margin says how far a sensor is from pain now. It does not say if today is better or worse than usual. This step adds an expected level per signal, so a report can show "surprise", not only a raw number.

1. Expected level. For each signal (a numeric reading such as resource-oom margin, or a daily count such as good events) keep a double exponential smoothing (Holt) state: level and trend, two constants alpha and beta fixed in config (start 0.3 and 0.1). Plain Python, no new dependency. The writer computes tomorrow's expected value once, before the day starts, and appends it to the master log as a `predict.*` line (signal, day, expected, spread, model constants). The prediction is logged before the actual is known, so it cannot be fitted after the fact; the scorer only reads lines dated earlier than the actual.
2. Surprise. surprise = (actual - expected) / spread, where spread is the usual spread: an exponentially weighted mean absolute error of past predictions, never below a spread floor from config (so a flat signal does not give huge surprises). Reports print the raw count first, then the surprise next to it, e.g. `merged 7 (+1.4)`. The raw count is always shown; surprise alone never is.
3. The predictor is scored. Each day the scorer logs the error of yesterday's prediction (mean absolute scaled error against "same as yesterday"). A score worse than the naive guess for N days in a row, or an error that grows over a window, is a pain of its own: a new sensor `predictor-drift`, tagged `safety`, with its own margin (naive error minus model error). A broken predictor is then visible and not silently trusted.
4. Floor. Each signal has an expected-level floor in modules/pain catalog.json. The expected level is max(model, floor); the model can never lower it below the floor, so a long bad run cannot teach the system that bad is normal. Only a reviewed PR changes a floor (same rule as a safety limit). The writer refuses to start if a floor is missing; a new signal defaults to a floor equal to its first reviewed target, not to zero.
5. Rule 0212 stays. Expected level, surprise and score are report and ordering inputs only. A good surprise never closes, mutes, delays or down-ranks a pain case and never moves a limit. The responder, sensors, merge and guard tools must not read `predict.*` lines or the rewards store (the build step 5 grep test covers both). The one pain path here is item 3, and it only raises pain.
6. Gaming. The expected level rises with the actual, so an agent that pads a count gets a higher bar tomorrow, not a lasting reward; the per-fact counting rule and per-day cap from Design 2 apply before smoothing. A surprise above a cap (config) is shown but flagged "check the input" rather than praised.
7. Build steps (later cards, after step 4 of the list below): (a) Holt state and `predict.*` log line for one signal with a test and a mutation that reads the actual into the prediction; (b) surprise in the report; (c) scorer and `predictor-drift` sensor; (d) floors in catalog.json plus a test that a missing floor refuses to start; (e) extend the separation test to `predict.*`.

Open questions for the review below: seasonality (weekdays differ; Holt has none, start without and score it), a cold start (no history: expected = floor, surprise not shown for the first 7 days).

### Review of this section
A fresh subagent reviewed the section (8 findings). All are folded in as rules for the build cards:
1. Floor is a report bar only, never a pain limit. A signal at or under its floor shows its own report line "below floor for N days", independent of surprise, so a stuck signal is not read as "as expected".
2. Padding: surprise is taken against the higher of the Holt value and a trailing median (changed in #3090), so a dip then spike does not look good. Test: a scripted dip-then-spike series.
3. Spread is bounded above and below in config, and the spread used is logged in the `predict.*` line so a test can replay it.
4. Cold start: level = first actual, trend = 0; a missing day is absent, never zero; no surprise shown for 7 days and no `predictor-drift` until 14 scored days. Test: a gap in the series.
5. Seasonality: also score a same-day-last-week baseline; add a weekly term when that baseline beats Holt for 4 weeks in a row.
6. `predictor-drift` values (N, window, limit) go in catalog.json; the margin uses a window mean with a floor on the denominator. Mutation test: a model worse than naive must make it fire.
7. Trust path: the scorer accepts a `predict.*` line only if it was written before the day began (append order or file mtime, not the date field in the line). Test: a backdated line is rejected.
8. Separation: `predictor-drift` reads only the scorer's `score.*` output, never `predict.*` or the rewards store; the grep test allows exactly that one file. This exception is written in decision 0221. The drift sensor can only raise pain and no good surprise can mute it.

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
