# Lesson: run the parts check first; the card's counts may be stale (#2516)
Topics: testing

Card #2516 said four READMEs lacked bullets, but the check passed for them (it skips README.md itself); only major-digest failed, because bullets headed by `tools/...` are not parts of the module. Run the new test before editing, and fix what it names.
