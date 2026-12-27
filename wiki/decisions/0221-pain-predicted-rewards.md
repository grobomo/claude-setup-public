# 0221: Pain rewards get a predicted level, scored and floored (#3064)
<!-- Index: 0221 Pain predicted rewards || proposed, extends 0212, part of #1728 -->
Topics: monitoring

Status: accepted 2026-12-26 (#3402 backlog sweep: main implements it, tools/fill-pain-inputs:55); was proposed 2026-12-25 (card #3064, part of #1728). Extends decision 0212 (wiki/decisions/0212-pain-positive-signals.md), which is not edited and still holds in full. Plan: the "Prediction step" section of wiki/plans/pain-positive-signals.md.

## Context
0212 gives each sensor a signed margin and code-verified good events. A raw margin or count does not say if a day is better or worse than usual, and a fixed target is either too easy or too hard as load changes.

## Options
1. Raw numbers only (0212 as it is).
2. Fixed targets per signal, set by hand.
3. A daily expected level per signal from double exponential smoothing, logged before the day; reports show raw count plus surprise; the predictor is scored; the expected level has a reviewed floor.
4. A learned model (seasonal or ML) with a library.

## Choice
Option 3. The 0212 rule stays: a good event, margin or surprise never closes, mutes, delays or down-ranks a pain case, and never moves a limit. The only new pain is `predictor-drift` (a safety sensor), which can only raise pain. It reads only the scorer's `score.*` output, never `predict.*` or the rewards store; the separation test allows exactly that exception.

## Why
- Option 1 gives no sense of "usual"; option 2 needs a hand edit whenever load changes and still rewards padding.
- Holt smoothing is a few lines of plain Python, no dependency (rule: fewer third-party parts), and easy to test with a mutation. Option 4 adds a dependency and a model nobody can audit; a seasonal term can be added later if the score shows the need.
- Logging the prediction before the day stops after-the-fact fitting.
- Scoring the predictor stops a broken model being trusted; a floor stops it learning that bad is normal (the drift problem 0212 already names for adaptive limits).
- Surprise is shown next to the raw count, never instead of it, so a small spread cannot make a small change look big.

## Consequences
- Later cards build it in the order in the plan; none of it touches the pain path, and the separation test grows to cover `predict.*` lines.
- Floors change only by a reviewed PR.
