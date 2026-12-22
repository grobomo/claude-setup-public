# Lesson: a scenario that hand-writes the file a module produces hides a format mismatch (#1934)
Topics: testing

The manual-session scenario wrote mirror.json itself, using the key names session-brief reads. The real clock mirror used different names (`journal`, `user_waiting`) and left out running tasks' handoffs, so the brief would have shown no handoff and no waiting items from a real mirror. Letting the real producer (modules/clock/tick.py with HUB_MIRROR) write the file exposed it at once. Rule: in a scenario, produce each input with the real code that makes it; a hand-written fixture only proves the reader agrees with the fixture.
