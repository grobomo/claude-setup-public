# Lesson: a deletion check must read inside compressed files and count what it cannot read (#4749)
Topics: security shell-and-scripts
<!-- Index: Lesson: --find reads inside gzip and counts unreadable files (#4749) -->

A --find that only reads raw bytes says "found 0 files" for a customer text sitting inside a .gz or .tar.gz (the console export is a tar.gz). Detect gzip by the first bytes, stream-search in overlapping chunks (no temp copy of customer data), and count an unreadable, truncated or over-cap file as found, so exit 0 means every file was read in full.
