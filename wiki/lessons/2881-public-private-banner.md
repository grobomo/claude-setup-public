# Lesson: show a page's visibility in words in one fixed bar, derived from the one rule that decides it (#2881)
Topics: wiki-and-docs

The wiki already knew which pages were private (the `--private` folder), so the banner reuses that set instead of a second rule that could disagree. Header, banner and theme button share one fixed box: two separate fixed bars needed hand-tuned offsets and would overlap on a wrapped line. The theme script loads in `<head>` so a saved choice applies before first paint.
