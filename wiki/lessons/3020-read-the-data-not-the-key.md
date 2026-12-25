# Lesson: take a job name from the data a card cites, not from a free-text key (#3020)
Topics: workers testing

The ci role writes a cause slug in the card key, not the job name, so a closer that read the key never matched a run. The card body lists the runs; the runs' jobs API says which job failed. Cache what you read per card (one state file) so a 60 s clock job reads each run once.

Check: a fake gh with a slug-keyed card whose run failed job X closes after 3 passes of X, and a second run makes no jobs call for it.
