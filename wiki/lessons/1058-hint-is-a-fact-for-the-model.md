# Lesson: a word-list hint must reach the model as a fact, never refuse in plain code (#1058)

Decision 0052 made the sensitive-word check a routing hint in route-start, but L2 dispatch kept refusing on it before and after the model call, so 39 of 50 cards were turned away on words alone. When a rule is changed from "refuse" to "hint", grep every caller (`hint(`, the old message text), not only the one you were editing, and keep the model prompt in step with the code.
