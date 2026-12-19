# Lesson: poll a remote host with a per-host call cap, a short timeout and a skip window (#1488)
Topics: workers

A down host costs its full ssh timeout on every call. Cap calls (1 per minute), cut at 10 s, then skip the host for 5 min and keep a state file. Log the calls per hour so a runaway shows up. Test it with a fake ssh that hangs.
