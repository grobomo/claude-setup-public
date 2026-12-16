# Lesson: a status path read as a file was a directory (#717)

- Symptom: remote worker showed "idle since ?" (#717).
- Cause: worker-launch read STATE/status as a file, but the hook
  writes STATE/status/NAME.json. The OSError was swallowed, so
  the answer always had status null, and no test noticed.
- **Lesson:** when a reader swallows errors, add a test that
  the happy path returns real data, not just "no crash".
