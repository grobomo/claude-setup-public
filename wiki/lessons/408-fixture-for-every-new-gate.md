# Lesson: a new gate needs a passing fixture in every old test (#408)

The router now asks "did this worker pass the exam?" before it hands out a hinted card. The old tests had no exam file and no hint command, so without a default "everyone passes" fixture they would have called the real route-start. Fix: the test header exports EXAM (claude2-4 pass) and a fake ROUTE_HINT_CMD, and only the new tests use claude5 (no row).

Also: do not rename old checks with a blanket sed. A pattern like `s/H1/HX1/` hit every older check with the same prefix. Give new checks a new prefix at the start, and write them with a script file, not a heredoc that contains a second `EOF` (the inner one ended the outer early and ran test lines as shell).

Check: `git diff tests | grep '^-'` shows no removed or renamed old checks.
