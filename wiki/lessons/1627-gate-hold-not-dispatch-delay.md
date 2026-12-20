# Lesson: an alarm limit below a gate's own floor fires by design; subtract the gate's hold first (#1627)
Topics: workers testing

A watchdog that measures "free worker -> next start" must not count time the admission gate holds on purpose (settle 180 s > limit 120 s). Split the delay: gate-held time (already shown as host-busy, fixed at its cause) versus the rest, and alarm on the rest only. Source: P0 #1420.
