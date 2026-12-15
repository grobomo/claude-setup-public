# Lesson: adding an element to a page can break tests that pin its exact HTML (#574)

I added one button inside `#updv`. Two old checks (SR2, CS2) compare the page against a long exact HTML string, so both failed even though nothing was wrong. The failure output (a JSON dump) did not name the cause.

Check: after any markup change, run the whole `test_serve_comms_app.sh` once, not only the new test; grep the test for the neighbouring id (`grep -n 'id=\"updv\"'`) before editing, and update every pinned copy. Also: this box has no node or browser, so keep new logic in Python where it can run here, and keep the JS thin and text-checked, with the real swipe test in take-screenshots.py (CI).
