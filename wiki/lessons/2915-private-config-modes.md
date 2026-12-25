# Lesson: a private config folder needs chmod, not just mkdir -m, because old folders and old files keep their mode (#2915)
Topics: testing shell-and-scripts
<!-- Index: Private config modes: chmod on re-run, mode arg for write_atomic (#2915) -->

- `mkdir -m 700` and `umask` only act on NEW things; a 755 folder or 644 file from an older install stays open. The installers now also `chmod` every run.
- `mkdir -p -m` sets the mode of the last folder only, so list each private folder.
- `write_atomic(..., mode=0o600)` forces the mode; without `mode` it keeps today's behavior (an existing file keeps its mode).
- A mutation that removes one of two redundant protections is "not caught"; keep a single protection per file so each mutation matters.
