# Lesson: a PR the router holds cannot conflict yet, so it must not block new cards (#3769)
Topics: router

A red PR of a non-P0 card gets no fix run until the P0 ends (#555). Its files cannot clash with P0 work now, so the split overlap check (#1593) ignores it; green or P0-card PRs still block.
