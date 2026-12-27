# Lesson: a fallback to stale data must be bounded and say so on stderr (#3562)
Topics: testing shell-and-scripts

The board call can time out; the pain producer now reads PAIN_BOARD_CACHE up to PAIN_BOARD_STALE_MAX_S (600) old, with one stderr line naming the age. Gotcha: the age in the line includes the timeout wait (302 s, not 300), so a test must match a range, not an exact number. Hide the first failure line (raise, not print) or the fallback logs two lines.
