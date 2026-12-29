# Lesson: stamp a side effect once per alarm episode, and give report-only callers a short timeout (#3813)
Topics: testing shell-and-scripts

A `show` that raises pain on every call floods the log. Keep a "raised" stamp in the per-alarm state entry; it dies with the entry when the alarm clears, so the next episode raises again. Side-effect calls made from a read path need short timeouts, so a slow helper cannot hang it.
