# Lesson: a dependency check that reads only import statements misses files loaded by path, so parse importlib calls too (#2376)
Topics: testing deploy-and-services

- Seen: tools/check-steps-pins passed a steps file that pinned modules/pain/sensors/state-mismatch without modules/sync/sync.py, because the sensor loads sync.py with importlib.util.spec_from_file_location, not `import`.
- Rule: when a checker lists what a file needs, list every way it loads code (import, load by path, source/exec). Resolve only what is constant; report the rest as "skipped", never pass it silently.
