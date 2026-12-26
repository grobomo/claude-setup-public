# Lesson: a sensor that reads a folder gets a producer that prints a JSON snapshot of only what the sensor judges, and the folder var stays as the fallback (#3325)
Topics: pain testing

The pain writer saves one stdout per input file, but master-log-health, predictor-drift and detached-job-stale read folders. Copying the folder does not fit; moving the verdict into the producer would split the logic. The fix (card ND of #1728): the producer prints only the facts the sensor judges (seq runs instead of every line, mtimes instead of ages, so a file up to its max age old still gives the right age), and the sensor computes the verdict from either source with the same function.

- Store a timestamp, not an age: the input file can be minutes old when the sensor reads it.
- Do not name a key `age` in a split producer's value: tools/fill-pain-inputs then rewrites the file mtime.
- A guard test that every catalog sensor has an input row or a named reason catches the next sensor that silently says "would raise" forever.
