# Lesson: a batch poster must treat a per-item refusal as data, not as a stop (#2098)
Topics: general

The daily reflection filed cards in a loop and returned 2 on any `board add` error, so one "looks like a twin" refusal lost the whole day's comment (12-20, 12-21). Rule: in a loop that ends in one report, record each item's outcome (filed, already filed, not filed) and always post the report; raise an alert for the failures.
