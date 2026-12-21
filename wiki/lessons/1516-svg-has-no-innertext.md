# Lesson: SVG elements have no innerText, so page JS must fall back to textContent (#1516)
Topics: testing

The UX walker layout check called `e.innerText.trim()` on every element with a text node. Chart `<svg><text>` nodes have text but `innerText` is undefined, so `Page.evaluate` threw and the whole flows run ended with rc 2 (#1315 QA): no UX card was ever filed. Fix: `(e.innerText ?? e.textContent ?? '')`.

Two more points. One bad element in a page-wide JS loop kills the whole run, so a fixture with an SVG belongs in the tests of any JS that walks `querySelectorAll('*')`. And a test that needs a browser skips where there is none, so add a string check on the JS source too: a mutation then fails it on every machine.

Check: `python3 -I modules/claude/role-agents/ux-walker/tests/test_checks_layout.py` (check 8 and 8b).
