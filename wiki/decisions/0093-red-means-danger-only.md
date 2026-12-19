# 0093: Red means danger only; no worker color near red (#969, part of #914)
<!-- Index: 0093: red means danger only (#969) || accepted -->

Status: accepted (manager decision in #559).

## Context
UX walk finding 14 (#950): a normal status block used the same dark red as Stop all and the P0 dots, so it read as an alarm. In the app that red was claude2's worker color (#265); the manager ("claude") is purple. The extra palette (#940) also had orange and pink within 40 degrees of hue of the Stop all red.

## Options
1. Keep red, darken or lighten it. Fails: same hue, same meaning clash.
2. Give only the manager a new color. Fails: the clash is claude2's color, and orange and pink also sit near red.
3. Reserve red hues for danger; recolor every worker color that is near red; enforce it with a test.

## Choice
Option 3. claude2 is now gold. The extras are teal, magenta, lime (cycling). The manager keeps purple, which is distinct from all of them. Rule: every worker/manager color (card background and edge, light and dark) is at least 40 degrees of hue from `--stop`, `--danger` and `--danger-fg`. Grays (the black worker) have no hue and are exempt. `check-worker-colors.py` enforces it.

## Why
Color is a signal: if red means "act now" it cannot also mean "claude2 is working". 40 degrees is the card's number; the nearest remaining color (gold edge, hue about 46) clears it.
