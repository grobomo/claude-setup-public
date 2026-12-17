# Lesson: in a plan read by the planner, every numbered phase becomes a card, so a "later" step is not a phase (#1038)

The planner (refill-backlog-from-plans.py) files the first unbuilt numbered item under "## Phases" with no date gate. A "review after 4 weeks" item there would be filed the moment the phase before it merges. A fresh-subagent review caught it. Also: a trigger that waits for inbox entries (trigger-role-agent.py) cannot serve a timer-only role without writing an entry.

- Put dated or trial steps in a plain section, and say who files them.
- Check: run the planner dry run on the plan (`PLANS_DIR=DIR python3 -I refill-backlog-from-plans.py`); it names the phase it would file.
