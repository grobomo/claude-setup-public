# Lesson: when a gate refuses a few lines, cut them and re-check; do not drop the whole artifact (#4551)
Topics: workers testing

A 900 s draft was thrown away for one unproven sentence. Give every refusal path a cut-and-recheck step before "give up", and test it with a fake gate that refuses one line.
