# Lesson: a "run this by hand as each user" step gets missed; put it in the installer that already runs as each user (#2548)
Topics: deploy-and-services workers

Decision 0167 asked for a by-hand `disable --now` as each worker; claude2 kept the old timer. The worker installer runs before every worker run, so it now reads the same retired-units.txt as the main installer (decision 0191).

- Rule: a per-user cleanup step goes into code that already runs as that user, driven by the shared list, idempotent (skip when the file is absent, so a rerun prints nothing).
- Check: a fixture HOME test, plus a mutation that empties the list read.
