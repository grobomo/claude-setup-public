# Lesson: new data gets its own dir, not a new field in an old file

The app reads every file in STATE/remote-status as a worker block (name, time, text). Host CPU/RAM/disk went to a separate STATE/host-stats dir, so that reader never sees a record that is not a worker. **Lesson:** before adding a field or file next to an existing reader, check what else reads that directory.
