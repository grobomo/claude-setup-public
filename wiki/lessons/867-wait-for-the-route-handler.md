# Lesson: a button that disables is not proof the request was routed; wait for the held list, not the UI (#867)
Topics: testing

The #509 chat-pictures check held `/api/chat` with a `page.route` handler that appends to a list, then `answer()` did `held.pop()`. On a busy server the local check died with "pop from empty list": the page disables the Ask button and shows "sending..." before Playwright has run the handler (it runs on the test's next call into the browser), so the UI state is ahead of the list.

Fix: `lib/wait_held.py` polls until the list has an entry (state, not a fixed time); take-screenshots.py calls it before the busy check and before each `held.pop()`. Tests without a browser: test_wait_held.py (a stub page that fires the handler on the 7th wait; a wiring check that each `held.pop()` has the wait above it). Mutations: removing the wait call, and making the loop never see the list, are both caught.

Not fixed, not proven (this account cannot run the image, #694): the #215/#217 header wrap, the #187 wait_for_selector timeout and the light/dark "Target crashed" at the 700 MB container cap. Use the CI browser job (lesson 3431).

**Lesson:** when a test holds requests in a route handler, wait for the list to fill before popping it; "the UI says sending" only means the page asked.
