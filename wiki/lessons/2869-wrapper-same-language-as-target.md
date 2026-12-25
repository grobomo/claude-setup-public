# Lesson: a rename wrapper must accept every way callers ran the old file, including `python3 -I OLD`, so write it in the old file's language (#2869)
Topics: testing

The #2850 sh wrappers worked when run directly, but old unit drafts call `/usr/bin/python3 -I pod-beat`, and python3 cannot parse a sh file. A Python wrapper that sets os.environ and calls os.execv works both ways, and it keeps values with spaces too (no eval). Test every way the old name gets called, not only `./OLD`.
