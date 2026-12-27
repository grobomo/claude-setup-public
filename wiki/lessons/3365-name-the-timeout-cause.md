# Lesson: catch the timeout where it happens, or the tick row only shows the raw command (#3365)
Topics: planner

A subprocess timeout reaches the outer handler as "Command [...] timed out after N seconds". Name the cause at the call site and let the outer handler keep an existing why. Pair a longer run cap with an is-active skip so ticks never overlap.
