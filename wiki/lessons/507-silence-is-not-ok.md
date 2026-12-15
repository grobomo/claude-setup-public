# Lesson: a monitor's silence must not mean OK (#507)

- A tool whose "nothing to report" output is empty looks the same as "I am switched off" to the watcher that reads it. Give the off state its own line (here `ROUTER OFF`), even if the quiet mode stays quiet on purpose.
- A setting that lives only in a service's `EnvironmentFile` is missing in every other process (watchdog, hook). Read the file yourself, with the env var winning, and test both.
- Mutation: returning False before reading the file failed test A5c; printing the OFF line in `check` failed A5.
