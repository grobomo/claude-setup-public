# Lesson: new state in merge-sweep.json must join the end-of-run whitelist (#4655)
Topics: workers testing

The sweep rewrites `seen` at the end of each run and drops every key not in its whitelist. A new key looks fine in a unit view but is wiped, so the writer repeats each run. Test a second run with no change. Also check a scripted replace hit the intended line (two lines had the same ending).
