# Lesson: a file a timer writes for "today" must carry its date, and the reader must check it (#1253)

The daily timer writes `today.json`; if the timer stops, a reader that trusts the file would show yesterday's list forever. Stamp the file with the day it is for, and have the reader fall back to a live answer when the stamp is not today. A mutant that drops the date check (`if saved:`) is caught by a test that writes an old-dated file and expects `"source": "live"`.
