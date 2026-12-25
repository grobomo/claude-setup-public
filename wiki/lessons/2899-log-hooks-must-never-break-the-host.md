# Lesson: a log hook inside an alarm tool must swallow every failure (#2899)
Topics: testing

Emit master-log lines from worker-alarm with a subprocess and a broad except, so a broken logger never changes output or exit code. Test it with a missing command and a command that exits 3; mutate the except to prove the test notices. Fire once per episode by checking shown==0; log the clear when a seen entry with shown>0 leaves the active set.
