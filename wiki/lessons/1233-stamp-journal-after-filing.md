# Lesson: the journal is written before the cards are filed, so stamp it afterwards (#1233)

Topics: shell-and-scripts

The runner writes the journal, then a separate filer files cards. A count of filed cards is only known to the filer, so the filer edits the newest journal file after filing. Do it in a `finally` so a 0-card run is also stamped, and never let a stamping error fail the run.
