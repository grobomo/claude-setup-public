# Lesson: a temp dir you make, you delete in `finally`

On 2026-12-17 a worker on #1142 (workers clean their own /tmp) could not push twice: a pre-push test counted `chrome-*` dirs in the shared /tmp, and the other workers kept adding new ones. The cause was `capture-pages-over-cdp.py`: every run made a Chromium profile with `tempfile.mkdtemp()` and never removed it (168 dirs had piled up).

- Pair every `mkdtemp` with `shutil.rmtree(..., ignore_errors=True)` in `finally`, so the error path cleans up too.
- A test that counts temp files must use its own temp dir (set `tempfile.tempdir` or `TMPDIR`), never the shared /tmp: other users' runs race with it.
- Prove the check: run it against the old code and watch it fail.
