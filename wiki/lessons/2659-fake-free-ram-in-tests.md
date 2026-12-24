# Lesson: a test of code that reads host RAM must fake the reader, or a busy host fails it (#2659)
Topics: workers testing

Once a tick skips drafts under a RAM floor, every older test that expects a draft depends on the real MemAvailable. Give all test classes a default fake with plenty of RAM (fake_ram in tests/phase5/test_shadow_tick.py), and set the low value only in the test about the skip. Source: #2659.
