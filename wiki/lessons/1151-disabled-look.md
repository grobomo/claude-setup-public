# Lesson: a `disabled` attribute alone is not feedback; give the state a look and test the computed style (#1151)

The Ask button had `disabled` set during a send but the same color as enabled, so it looked tappable. Put the look in CSS (`:disabled`), set `aria-disabled` through one helper, and assert computed opacity, cursor and the attribute in the browser test at the state's own screenshot step.
