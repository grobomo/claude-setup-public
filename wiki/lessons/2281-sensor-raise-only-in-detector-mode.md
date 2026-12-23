# Lesson: a pain sensor that also raises must raise only on an explicit flag (#2281)
Topics: pain

verify.cleared() runs a sensor to check a pain is gone; a raise inside that run would re-open the pain it is closing. So the sensors raise only when PAIN_RAISE=1 (the detector run). The coverage test reads the call line (--kind, --source on one line), so the calls sit in a table, one line per RCA. Source: #2281, #1976.
