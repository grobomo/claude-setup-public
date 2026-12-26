# Lesson: a "test reads X" guard must count files, not the directories a test puts on sys.path (#3319)
Topics: testing

A first scan of tests/phase5 counted `sys.path.insert(..., "modules", "phase5")` as a read of the whole modules/phase5 directory and flagged four tests as gaps, though each test only imports one or two modules there. The import lines already name the real files. Counting the directory would push every test to map all of modules/phase5, which runs it on every unrelated change (the opposite of lesson 1913's goal).

- Rule: in a read-mapping guard, resolve imports to their files, and count a named path only when it is a file.
- Check: `bash tests/test_phase5_tests_read_mapped.sh` lists no bare-directory gaps.
