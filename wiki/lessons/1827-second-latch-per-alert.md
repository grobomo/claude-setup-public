# Lesson: give each alert kind its own latch and state file (#1827)
Topics: deadman

A second alert on the same checker (stale backup next to a missing ping) must not share the first one's state: one shared latch would hide a new outage while another is open. Same function shape, separate state file and key prefix, so file channels never collide.
