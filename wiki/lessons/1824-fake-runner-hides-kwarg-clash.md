# Lesson: a fake runner hides a real wrapper's keyword clash (#1824)
Topics: testing
A test that injects a fake runner never runs the real `run()`, so `subprocess.run(timeout=120, **kw)` with a caller `timeout=` crashed on first live use. Call the real wrapper once with the caller's kwargs, and use `kw.setdefault` for defaults a caller may override.
