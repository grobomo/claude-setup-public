#!/usr/bin/env python3
"""Weekly human spot-check sampler (#3188).

Plan: wiki/plans/pain-outside-scorer.md, step 7 and risk 11
(spot-check gaming: sampled after the week, stratified by size).

pick(cards, week_end, n=5, rng=None) -> list of cards.
A card is a dict with "merged_at" (ISO 8601 text or a datetime)
and "size" (a number, e.g. lines changed). Eligible: merged
strictly before week_end. Eligible cards are sorted by size and
split at the median: the lower half (len // 2) is "small", the
rest "large". About half of n comes from each half; a short half
is topped up from the other. Fewer eligible than n: all of them.
rng: a random.Random; default SystemRandom (the scorer's own
randomness, not a seed an agent can guess). Pure, no network.
"""
import random
from datetime import datetime, timezone


def _when(v):
    if isinstance(v, datetime):
        d = v
    elif isinstance(v, str) and v:
        d = datetime.fromisoformat(v.replace("Z", "+00:00"))
    else:
        return None
    return d if d.tzinfo else d.replace(tzinfo=timezone.utc)


def pick(cards, week_end, n=5, rng=None):
    rng = rng or random.SystemRandom()
    end = _when(week_end)
    ok = [c for c in cards
          if _when(c.get("merged_at")) is not None
          and _when(c.get("merged_at")) < end]
    if len(ok) <= n:
        return list(ok)
    ok.sort(key=lambda c: c.get("size", 0))
    small, large = ok[:len(ok) // 2], ok[len(ok) // 2:]
    k_small = min(n // 2, len(small))
    k_large = min(n - k_small, len(large))
    k_small = n - k_large
    return rng.sample(small, k_small) + rng.sample(large, k_large)
