# Lesson: after editing a plan's Phases, run the planner's own parser on it (#1074)

The planner picks the first numbered phase without "built: #N". A plan whose steps are all built, or all need gsu or the user, yields no card, and that is correct. Check with `candidate(path)` from `modules/claude/role-agents/refill-backlog-from-plans.py` (it takes a path, not text). **Lesson:** put user, gsu and deploy steps in a "Not in this list" line, never in the numbered list, or the planner files a card a worker cannot do.
