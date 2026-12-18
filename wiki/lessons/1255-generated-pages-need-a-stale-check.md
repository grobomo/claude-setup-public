# Lesson: a generated page needs a --check that fails when it is stale, not only when input is missing (#1255)

The topic pages are built from topics.map. A check that only looked for records with no topic would let someone edit the map and forget to rebuild. `--check` also rebuilds in memory and compares with the files on disk, and flags orphan pages.

Check: change a map line, run `--check` without rebuilding: it fails (test "stale page fails").
