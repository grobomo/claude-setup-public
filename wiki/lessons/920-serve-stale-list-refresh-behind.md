# Lesson: time the build before caching it (#920)

The comms app's /api/list took ~7 s, so the guess was "the JSON is too big". With 538 stub cards the row build took 4 ms and the JSON dump 5 ms; the time was the 6 serial GitHub page reads on each cache miss.

- Measure each stage with a stub before choosing a fix. A cache of the built JSON would have saved 9 ms.
- A TTL cache still makes one unlucky load wait. Serve the stale copy and refresh once in the background (single flight), with a hard age limit.
- Check: `python3 -I modules/comms-app/tests/test_list_stale_refresh.py`; set the stale limit to -1 and it fails.
