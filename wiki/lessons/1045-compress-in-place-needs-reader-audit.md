# Lesson: before compressing files in place, find every reader and test each on both forms (#1045)

Gzipping old Claude transcripts (X.jsonl -> X.jsonl.gz) is safe only if nothing still globs for `*.jsonl`. Grep for the path (`claude/projects`) AND for the extension (`.jsonl`): four readers needed a change, one (the live task-line writer) did not, because it only reads files under 15 minutes old. One test runs each reader on a plain and a gzipped copy of the same data and compares the output, so a reader added later shows up as a failing comparison.

Safe in-place compression: write to `X.gz.tmp`, copy the mtime, check the original did not change (mtime and size), `os.replace`, then unlink the original. Skip symlinks, files open by any process (`/proc/*/fd`), and never overwrite an existing `.gz`.

Check: `bash modules/monitoring/disk-monitor/tests/test_transcript_readers_gz.sh`.
