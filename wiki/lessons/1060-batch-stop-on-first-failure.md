# Lesson: loop over model batches and break on the first failure (#1060)

A newest-first list cut to N never reaches the old backlog. Process more, but in fixed-size batches, and `break` on the first failed call so a broken model costs one call, not six.

- Test the stop with a fake that fails on call 2: assert exactly 2 calls and that batch 1 labels were kept.
- Mutation: replace the `break` with `pass`; the test must fail (run-mutation: CAUGHT).
