# Lesson: a cache tuned for speed must be bypassed before a negative verdict (#2062)
Topics: router testing

The router kept one PR-list snapshot per tick (#1350) to save time. That is fine for "is there anything new", but "the worker made no PR" is a claim of absence: a stale snapshot makes it false. Pattern: answer from the cache first, and only when the answer would count a failure, ask again with the cache off. The cost is one extra call per empty result, not per row.
