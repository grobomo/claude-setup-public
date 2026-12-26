# Lesson: add a directory mode to a file CLI as a branch before the old file check, so the old path and its tests stay byte-for-byte the same (#3210)
Topics: testing pain

tools/verify-pain-chain gained a directory mode by an `os.path.isdir` branch placed before the existing `isfile` check; the single-file code and its four tests did not change, which is the proof that the old call is unchanged. An empty directory is a usage error (exit 2), not "chain ok": nothing checked must never read as passing.
