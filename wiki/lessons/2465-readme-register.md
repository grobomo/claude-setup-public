# Lesson: a check that needs a hand-added line misses new files; add a register that fails on the gap (#2465)
Topics: testing wiki-and-docs
<!-- Index: README register lesson || every README is listed or skipped with a reason (#2465) -->

A README was checked only if someone added it to the parts test, so new ones went unchecked. tests/test_every_readme_is_checked.sh now fails any README that is neither in that LIST nor in tests/readme-checks-skip.txt (PATH, tab, REASON).

**Lesson:** when coverage depends on remembering, test the gap itself: enumerate the files and fail on any not registered. Make a stale register line fail too, so the register cannot rot.
