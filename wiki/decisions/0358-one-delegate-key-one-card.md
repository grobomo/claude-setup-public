# Decision 0358: one delegate key is one card (#5212)
<!-- Index: Decision 0358: one delegate key is one card || #5212 -->
Topics: workers

## Context
The feed drops a key forever once any card title names it (#4113). A TEXT asking for several cards lost its other parts (RCA 0254).

## Options
A: refuse such a TEXT at filing. B: the feed waits until every part has a card. C: a sensor counting unmet Done-when.

## Choice
A. It is the one place that sees the text before a key exists, it is deterministic, and an override (--several-cards) keeps a real one-job case possible. B needs free-text part parsing; C only detects.

## Why
Prevent, not detect: cheapest and hardest to bypass by accident. Limit: the regex catches "N cards" and "cards for parts", not every phrasing; the proof signal (7 days) shows misses.
