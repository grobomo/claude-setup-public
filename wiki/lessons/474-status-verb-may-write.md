# Lesson: a tool's "status" command is not automatically read-only; for a watcher, open the data file read-only yourself (#474)

The office watchdog had to read the GitHub relay state "read-only". The obvious way was to run `tools/secretary status`, which prints `failing yes/no`. But its `db()` helper, called by every verb, runs `CREATE TABLE IF NOT EXISTS`, `ALTER TABLE` and `chmod` on the database. A watcher that calls it every 5 minutes is then a writer: it can migrate or lock the live database while the relay writes to it.

Fix: open the file with sqlite's read-only URI (`sqlite3.connect("file:PATH?mode=ro", uri=True)`, see https://www.sqlite.org/uri.html) and run the same SELECT as the tool's rule (`blocked()`), with a comment pointing at it so the two stay in step. A missing file stays missing (mode=ro does not create it).

Check: a test hashes the db before and after a run (`md5sum`) and expects the same hash.
