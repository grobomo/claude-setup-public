# Lesson: a new button placed before an old one can silently retarget tests that pick "the first button" (#384)

The P0 button joins the stop bar beside Stop all. Putting it first would have passed every shell test, but the browser test clicks `#stopbar button` (Playwright takes the first match) and expects Stop all: it would have tapped P0 instead, failing in CI far from the cause, or worse, testing the wrong control. Before adding a control next to an existing one, grep the tests for selectors that pick the container's first child (`#bar button`, `.first`, `querySelector`), then either add the new control after the old one or give the old one an id and update the tests.

Check: `grep -n "#stopbar button" modules/comms-app/tests/*` before changing the stop bar; PU1 asserts the order and the browser test `p0_mode` fails if P0 becomes the first stop-bar button.
