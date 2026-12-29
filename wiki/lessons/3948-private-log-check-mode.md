# Lesson: a "private" log must be checked for its mode when it already exists, not only set when created (#3948)
Topics: security testing

O_CREAT with 0600 only applies to a new file; an old 0644 log stayed readable. Check fstat on the opened fd (no race) and refuse before writing. Source: #3948, #3608.
