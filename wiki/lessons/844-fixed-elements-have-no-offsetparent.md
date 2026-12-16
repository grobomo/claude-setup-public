# Lesson: a browser check that skips "not visible" elements must fail when it finds none, because `offsetParent` is null for a position:fixed element (#844)

The #844 browser check measures the floating approve bar, the back-to-top button and the last list row, and skips any that are not visible. The first version used `e.offsetParent` as "visible". For a `position:fixed` element placed against the viewport `offsetParent` is null ([MDN, HTMLElement.offsetParent](https://developer.mozilla.org/en-US/docs/Web/API/HTMLElement/offsetParent): null when "the element has the position property set to fixed and its containing block is the viewport", checked 2026-12-16), so both fixed elements read as hidden. The bar check failed loudly, but the back-to-top check would have been skipped in silence.

A mutation found a second silent skip: with the list padding removed, rows were plainly under the bar in the screenshot, yet the check passed. The last `#list>li` is a hidden copy row (#186), so "last row" was null and skipped.

**Lesson:** use `e.getClientRects().length` for "is it rendered" (works for fixed elements), pick the last *visible* element, and turn "nothing found to measure" into a FAIL, not a skip. Then break the CSS on purpose and check the browser test goes red.

Check: `approve_float` in modules/comms-app/tests/take-screenshots.py fails "no visible list row" or "back-to-top not shown" instead of skipping; the padding mutation fails it ("last row under the bar").
