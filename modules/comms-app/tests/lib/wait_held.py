"""wait_held(): wait until a held request has really arrived (#867).

take-screenshots.py holds /api/chat with a page.route handler that
appends the request to a list. The page disables the Ask button and
shows "sending..." BEFORE the handler has run (Playwright runs it
later, on the test's next call into the browser). On a busy server
that gap is long: held.pop() then failed with "pop from empty list"
(#509 check). Wait for the state (the list has an entry), not a time.
No browser import: a stub page tests it (test_wait_held.py).
"""


def wait_held(page, held, tries=100, step=100):
    """Poll until held is not empty; True if it is, else False
    (the caller's own check then says what is missing)."""
    for _ in range(tries):
        if held:
            return True
        page.wait_for_timeout(step)
    return bool(held)
