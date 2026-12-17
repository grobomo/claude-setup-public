# Lesson: CSS keyed on a worker name breaks for every new worker; emit rules for a range, and test the range (#940)

The app styled only `[data-w=claude]`..`claude5`, so claude6 rendered unstyled and the live `same-style` check failed. CSS cannot compute "number mod N", so the rules for claude6..claude60 are generated in Python from one palette list. `check-worker-colors.py` now fails if a color repeats, a palette entry lacks contrast, or a worker in the range has no rule.

Gotcha: the checker finds `body{...}` only after `}` or whitespace, so appended CSS must start with a newline.
