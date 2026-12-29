# Lesson: when a log fills a disk, group it by who wrote it, not only by what (#4069)
Topics: security deploy-and-services

- Point: the program name (grep) did not tell which caller to fix. A parent and argv-size grouping names the caller, still without logging any argument.
- Gotcha: sudo.log has no parent field. Approximate it from record order, and say so in the output.
