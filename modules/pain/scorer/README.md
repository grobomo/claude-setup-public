# Pain scorer: chain and counts
<!-- Index: Pain scorer chain and GitHub counts || part of #1728, card #3092 -->

First step of the pain scorer. No root, no timer.

- `pain_chain.py`: `append(path, data)` adds a JSON line holding the hash of the previous line; `verify(path)` returns `(ok, bad_line)`. Editing any earlier line breaks the next line's link.
- `count_github.py`: `count(prs)` takes `gh pr list --state all --json number,title,mergedAt` output; merged = has `mergedAt`; reverted = merged with a title starting "Revert".
- `predict_error.py`: `score(series, predictions)` pairs each day's actual with its prediction and the naive guess "same as yesterday" (only if yesterday has an actual; a missing day is absent, never zero); `mase(rows, window, floor=1e-9)` = mean error / mean naive error over the last `window` rows with a naive guess (#3104). Test: `python3 -I tests/pain/test_predict_error.py`

Test: `python3 -I tests/pain/test_pain_scorer_chain.py`

Limit: the chain detects edits, not deletion of the last line.
