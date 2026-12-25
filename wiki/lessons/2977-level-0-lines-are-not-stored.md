# Lesson: tools/master-log drops level 0, so write a "drop" kind at level 1 and let a rule drop it (#2977)
Topics: testing

A level 0 add returns "written: False", so master.jsonl never shows it. A kind that should be stored but raise no pain is written at level 1, and its rules file gives it level 0 (the rules layer drops it, #2988). Test the writer call with a fake command that records its arguments.
