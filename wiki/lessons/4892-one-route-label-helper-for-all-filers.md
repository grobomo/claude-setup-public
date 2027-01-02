# Lesson: a rule every card filer needs lives in one shared helper, not in one filer (#4892)
Topics: workers board-and-github

#4561 fixed the route label in one filer (p0_step) and the delegate clock filer (#4864) went on filing unroutable cards. **Lesson:** when a fix is about what every caller of `board add` must do, grep for all callers, put the rule in one module (tools/filer_route_label.py) and test each caller against it. Gotcha: a test of one filer's output cannot see that another filer has no rule.
