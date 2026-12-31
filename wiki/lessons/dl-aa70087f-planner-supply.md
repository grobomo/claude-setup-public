# Lesson: when a queue grows, compare items in per day with items out per day before tuning one stage (dl-aa70087f)
Topics: workers

Each planner tick looked healthy (no timeouts after #4039), yet 159 delegates a day went in and 41 came out. The ask cap was right for its goal and still the bottleneck. Measure the flow end to end; then look for work done twice (here: re-planning a delegate that was already a full spec) before buying more capacity.
