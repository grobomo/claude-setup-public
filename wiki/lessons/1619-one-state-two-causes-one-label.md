# Lesson: when one state has two causes, record the cause, not just the state (#1619)
Topics: comms-app workers

The router's host-busy state fires on low MemAvailable or high load, but the app labelled it "waiting for RAM" always, so a load hold showed RAM with RAM under 50%. The router now puts its reason in the verdict ("why") and the app picks the label from it.

**Lesson:** a label derived from a state alone lies when the state merges causes. Check each state's writers for several reasons.
