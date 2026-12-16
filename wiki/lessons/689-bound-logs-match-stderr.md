# Lesson: bound every append-only log, and match errors on stderr only (#689)

#669 shipped a call log that grew forever and a rate-limit check that scanned stdout too. A failed `gh issue view` on a card that quotes "secondary rate limit" would have started a 60 s backoff. PR 466 merged on green CI 20 s before the review landed, so both fixes came as a follow-up.

- A log a tool appends to on every call needs a size cap from day one: over the cap, keep the newest half (temp file, then `os.replace`).
- Decide an error from the error channel (stderr) and the exit code, never from data the command prints (stdout can be user text).
- Make the cap an env var so a test can trigger it with a small file.

Check: `bash tests/test_gh_limit.sh` (GL16, GL17).
