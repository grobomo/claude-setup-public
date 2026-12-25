# Lesson: judge a job by its newest result, not any past failure (#2870)
Topics: monitoring

A health check that reads history must take the newest row per job (and per entry of a run's jobs list), or one old failure raises a card forever. Test the "old failure, newest ok" case.
