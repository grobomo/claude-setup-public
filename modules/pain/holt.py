"""Holt expected-level function (#3086, plan pain-positive-signals step 7a).

Double exponential smoothing. Pure: no files, no log, no rewards store.
state is None (cold start) or {"level": x, "trend": y}.
step(state, actual) -> new state; actual None = missing day, state kept.
expected(state, floor) -> max(model forecast for the next day, floor).
The forecast reads only the state, so it never sees the day's actual.
"""
ALPHA = 0.3
BETA = 0.1


def step(state, actual):
    if actual is None:
        return None if state is None else dict(state)
    if state is None:
        return {"level": float(actual), "trend": 0.0}
    prev = state["level"]
    level = ALPHA * actual + (1 - ALPHA) * (prev + state["trend"])
    trend = BETA * (level - prev) + (1 - BETA) * state["trend"]
    return {"level": level, "trend": trend}


def expected(state, floor):
    if state is None:
        return floor
    return max(state["level"] + state["trend"], floor)
