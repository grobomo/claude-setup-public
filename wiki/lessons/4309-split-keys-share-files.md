# Lesson: count a claim only for a key the run can really take (#4309)
Topics: runner

A picker that counts a claim before the splitter accepts the key burns the retire budget on keys that were never tried. Filter conflicts (same file) before counting, in the one place that holds the lock.
