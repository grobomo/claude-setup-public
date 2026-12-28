# Lesson: cap a step timeout by the time left in the run (#3730)
Topics: runner

A fixed per-step timeout can outlive the run. Use min(step timeout, budget - elapsed) so a late step is cut with a named result, and count the step's own timeout in the module-level budget assert.
