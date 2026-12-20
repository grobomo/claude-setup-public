# Lesson: an edge-only trigger never retries; re-run while the state holds (#1663)
Topics: monitoring
<!-- Index: Edge-only alarm actions never retry (#1663) -->

An action run only on the "fire" edge is lost if it fails or is not installed yet, and the alarm stays on. Fix: while the alarm is on, repeat on a timer and retry at once after "not installed" or "failed". The log is the state, so no state file is needed.
