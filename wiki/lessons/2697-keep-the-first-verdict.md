# Lesson: keep a real verdict once, never keep a crash (#2697)
Topics: testing workers

A shadow judges what the live side judged once, at post time, so the first verdict stands. Key it by a hash of the text. Keep only exit 0 or 1; a crash or timeout is a refusal for this call and is checked again next tick (#1805), otherwise one broken run would freeze a wrong verdict.
