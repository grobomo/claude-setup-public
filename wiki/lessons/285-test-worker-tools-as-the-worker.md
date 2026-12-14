# Lesson: a tool meant to run as a worker must be tested as that worker, on the real account (#285)

`tools/self-merge-pr` passed its tests, yet no worker merge ever worked. Run as claude4 on a real PR, it failed three ways the tests could not see: no `board.env` in worker homes, `gh` not on PATH under `sudo -u` (sudo resets PATH; `bash -lc` fixes it), and the review step reads the card from the board repo, which worker tokens cannot read by design (least privilege). Tests ran as the manager, with the manager's config and token.

Check: after building a worker-side tool, run it once with `tools/as-worker WORKER STEP bash -lc '...'` against a real PR, using `--dry-run`. A gate that needs a secret or repo the worker lacks belongs on the manager side instead (here: the merge sweep, PR 50).
