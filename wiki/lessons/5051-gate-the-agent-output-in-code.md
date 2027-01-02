# Lesson: a research agent's "I checked" must be a file a script can check (#5051)
Topics: workers testing

A forked skill denies Write (#4093), so an agent that must return a file needs a tool that saves it. Put the save and the gate in one command (`research-gate --keep`): the agent cannot save without being checked, and the tests use fixture files (3 threads fails, 5 passes) instead of prompts.

Check: `bash modules/claude/research/tests/test_research_gate.sh`.
