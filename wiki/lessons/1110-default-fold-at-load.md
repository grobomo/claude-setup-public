# Lesson: a "start folded every visit" default is one line at load that adds the group to the saved fold list, so the tap/save code stays untouched (#1110)

The comms app saves group folds in localStorage "fold" (#228). To make Verify start folded on every page load, the page adds "Verify" to that list once at script start, before the first render. A tap still unfolds it and saves that, but the next load folds it again. No new state, no second code path for rendering.

- Gotcha: a folded group also hid its search hits. A default fold the user did not choose must not hide search results, so filter() ignores the Verify fold while a search is typed.
- Check: tests/test_verify_fold.py (text) and the #1110 block in take-screenshots.py (browser: fold=[] load, load after unfold, search).
