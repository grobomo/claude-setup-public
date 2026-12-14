# Lesson: page a growing log by a cursor from the oldest end, not by page number (#283)

Infinite scroll over an append-only log: if the client asks for "page 2" while new lines arrive, every row shifts and the page repeats rows. Count from the oldest end instead: the server returns the 50 rows before position N and the next N. Appends never move older rows, so no repeats and no gaps.

Gotcha: a mutation that breaks the cursor makes a test that loops "until next is null" run forever. Put a timeout on such loops, and read a hang as "caught".

Check: `bash modules/comms-app/tests/test_serve_comms_app.sh` (AL10-AL12) and the browser step in take-screenshots.py (CI).
