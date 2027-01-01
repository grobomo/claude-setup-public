# Lesson: when the router holds work on purpose, the alarm shows one held line, not an alert (#4585)
Topics: workers testing
<!-- Index: Lesson: a held-on-purpose alarm is a quiet line (#4585) -->
A held line must not fire: skip it in the fire loop (no exit 1, no master-log, no pain) but still print it, so readers see why. Keep the alert key separate: when the hold ends, the real key is new and alerts at once.

**Lesson:** a test for a "first seen" alarm must run `show` once at T0, then again after the threshold, or nothing is due.
