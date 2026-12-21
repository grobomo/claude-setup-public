# Lesson: when pairing start and end events per window, pop the start even when the end falls outside the window (#1804)
Topics: workers
<!-- Index: Pair start/end events per window: always pop the start || #1804 -->

Wrong: `elif end and key in opened and in_window: out.append(end - opened.pop(key))`. A reply sent on day 1 never popped its message, so on day 2 the same key matched the old start and gave a 1-day latency; every later day looked dirty. Right: pop first, then keep the sample only if it is in the window. How we found it: the 72 h seeded run gave dirty days that should be clean. Check: seeded multi-day logs with repeated keys, not one day.
