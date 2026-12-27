<!-- Index: Lesson: a chained run needs a repeat guard (#3507) -->
# Lesson: when a run chains a second pass, filter by what the first pass posted (#3507)
Topics: workers testing

A second pass reads the same board and may return the same items. Key the guard on the last posted row of the tick log, not on memory. Gotcha: old tests with a fake board that stays starved now chain too; give them an off switch (PLANNER_CHAIN=0) and test the chain in its own cases.
