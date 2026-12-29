# Lesson: size an LLM ask by measured seconds per item, not a fixed count (#4039)
Topics: planner
Draft time follows output tokens, so a fixed item count times out whenever items get slow. Log seconds per posted item each tick, ask for ASK_BUDGET x timeout / p90 items, and halve the ask after a timeout. Gotcha: a timeout row has no posted items, so record the ask itself in the row.
