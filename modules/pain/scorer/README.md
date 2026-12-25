# Pain scorer: chain and counts
<!-- Index: Pain scorer chain and GitHub counts || part of #1728, card #3092 -->

First step of the pain scorer. No root, no timer.

- `pain_chain.py`: `append(path, data)` adds a JSON line holding the hash of the previous line; `verify(path)` returns `(ok, bad_line)`. Editing any earlier line breaks the next line's link.
- `count_github.py`: `count(prs)` takes `gh pr list --state all --json number,title,mergedAt` output; merged = has `mergedAt`; reverted = merged with a title starting "Revert".

Test: `python3 -I tests/pain/test_pain_scorer_chain.py`

Limit: the chain detects edits, not deletion of the last line.
