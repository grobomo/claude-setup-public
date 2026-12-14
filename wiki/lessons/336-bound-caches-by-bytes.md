# Lesson: bound a cache by bytes when its entries vary in size (#336)

- What: after PR #72 fixed the comms-app OOM, IMG_CACHE was still "bounded" at 30 entries. Each entry is a picture of up to 1 MB, so the real bound was 30 MB: as big as the whole app (~30 MB), inside a 160M MemoryMax shared with up to two ~48 MB gh children. A count limit only bounds memory when every entry is about the same size.
- Fix: IMG_CACHE_BYTES = 8 MB, evict oldest until the new picture fits, under a lock (picture() runs in many request threads).
- Gotcha in the test: `1 << 20 // 6` is `1 << 3` in Python (`//` binds tighter than `<<`), so the "1 MB" fakes were 96 bytes and the test passed for the wrong reason until a check failed. Write `(1 << 20) // 6`.
- Check: modules/comms-app/tests/test_comms_app_memory.sh C4 (30 one-megabyte pictures stay within the budget; mutants "count 30" and "no eviction" both fail it).
