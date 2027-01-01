# Lesson: a watchdog that counts tool calls must read each call's result and bound its scan at pass start (#4952)
Topics: testing general

The office watchdog counted rule:root from tool_use lines only, so sudo calls the PreToolUse hook refused (they never ran) became "breaks", and a call made during a slow pass was counted in that pass and the next. Count outcomes, not requests: read the matching tool_result, and cut each scan at the pass start time.

Check: python3 -I tests/test_office_rule_gate.py (tests m, n, o).
