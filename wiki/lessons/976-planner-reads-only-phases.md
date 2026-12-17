# Lesson: a parser that finds nothing looks like "no work" (#976)

The queue ran empty with 33 open plans. The planner reads only a "## Phases" numbered list; the plans used other formats, so it reported "no unbuilt plan phase" and nobody noticed a format gap. Idle workers were the first symptom.

Check: `python3 modules/claude/role-agents/refill-backlog-from-plans.py` dry output lists phases; plan-phases-lint (backlog) fails on a plan without one.

**Lesson:** when a reader of free-form docs returns empty, first count how many inputs it could parse at all. Pin the format with a lint, not a convention.
