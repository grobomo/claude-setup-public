# Lesson: a negative margin on a tap target hides the missing gap (#724)

A 44 px tap target looked tidy because `margin:-11px 0` pulled its box up into the row above (#724). The visible chip was small, but its tap area overlapped the Back button, so a tap meant for Back changed the priority.

**Lesson:** make touch targets 44 px with a real, positive gap (8 px or more); never use a negative margin to save height. Measure both boxes with getBoundingClientRect, not the look.

Check: `tests/test_header_button_gap.py` (HG1).
