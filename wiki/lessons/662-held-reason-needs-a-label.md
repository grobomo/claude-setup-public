# Lesson: log WHY work waited, not only that it waited (#662)

The shadow log said "allow" or "no" per tick. That cannot tell "RAM said no" from "RAM said yes but every account was busy", and only the second means a new account helps. A proposal rule built on the raw rows would add accounts during RAM spikes. Fix: the row carries `held` (no-account, gate, empty), so the rule counts the right cause and also demands that the other cause is rare.

Reusable: when a later decision depends on the cause of a hold, record the cause at the source, not a boolean.

Check: tests/test_propose_add_worker.sh R4 and R5 fail if the cause is mixed up.
