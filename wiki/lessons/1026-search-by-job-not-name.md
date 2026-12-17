# Lesson: before building a "not found" tool, search for the job it does, not only its planned name (#1026)

The leak-scan plan's Status line said `tools/scan-all-repos` was "not found", so a card asked to build it. It was already built in #205 ship 1, with a timer and an offline test, as `modules/monitoring/leak-scan/scan-all-repos-for-leaks.py`. The status check had searched for the planned file name; the build used a self-explaining name in a module folder instead. Building it again would have made two daily scanners.

Check: `grep -rl` for a distinctive part of the name (`scan-all-repos`) and for the job (`leak`, `daily`) across `tools/` and `modules/` before writing code; when a plan names a path, update the plan in the same PR that builds it under another name.
