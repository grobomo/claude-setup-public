# Lesson: retire an old system in dependency order, writers first, with a logged break-glass until the last step (#1813)
Topics: board-and-github workers

- Retire what writes shared state first (one writer per field), then what wakes or feeds the old controller, then the controller, then the timers. Each old part becomes a no-op on a switch before it is deleted.
- **Lesson:** list the old controller's jobs and name an owner for each before stopping it; the plan, not the stop, finds the orphaned job.
- Keep a break-glass path that is logged and marks the day dirty; delete it only after clean days show it unused.
