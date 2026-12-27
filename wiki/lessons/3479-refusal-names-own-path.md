# Lesson: match a gate refusal to a card only by text no other card has (#3479)
Topics: planner testing

A refusal reason can name a card by a line, a step key, a file path or an adopted #N. Paths and numbers are only safe to match when unique: a path two cards share, or the p0 number every card cites (#1728), would drop the whole batch, so `names_own` in modules/runner/start-planner-run skips them. Test the negative case (shared path, p0 only) next to the positive one.
