# Lesson: check-steps-pins does not see a file loaded with importlib by path, so prove a pinned tree by running it (#2367)
Topics: deploy-and-services
<!-- Index: Lesson: pin checker misses importlib loads (#2367) -->

The sensor `state-mismatch` loads `modules/sync/sync.py` with `importlib.util.spec_from_file_location`, and sync.py loads `taskcard.py` the same way. `tools/check-steps-pins` reads `import` statements only, so a steps file without the two sync pins still printed `PASS`. On /opt the sensor would crash and the pain would never clear.

Rule: for a steps file, copy only the pins into a throwaway tree and run the code there (tests/test_queue_2367_steps.sh runs verify.cleared on state-mismatch). Grep the pinned files for `spec_from_file_location` and `os.path.join(HERE` to find loads by path (lesson 2145).
