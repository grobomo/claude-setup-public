# Lesson: a width check must know every Markdown code form, not only fences (#987)

Markdown has two code forms: fenced and 4-space indented. A check that only reads fences passes the indented form (found in #985). Guard against false hits: an indented line after a list item is prose, and a diff hunk starts with unknown state.

**Lesson:** when you add a detector, also add the look-alike it must NOT flag (list continuation) and mutate both guards.
