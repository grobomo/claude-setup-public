# Lesson: a pinned tool must load from the pinned files alone; check imports, not just hashes (#2175)
Topics: deploy-and-services shell-and-scripts
<!-- Index: Lesson: pinned tools must import only pinned files (#2175) -->

A hash pin proves a file is unchanged, not that it runs: if it imports a sibling nobody pinned, it dies on /opt with ModuleNotFoundError (#2148). tools/check-steps-pins reads imports with ast (nothing runs) and fails on a repo module that is not a gsu-file SRC. First run found one real gap: 2146.steps pins modules/clock/tick.py but not modules/clock/mirror.py.

**Lesson:** when a check guards a copy, test the copy's closure (what it loads), not only its bytes.
