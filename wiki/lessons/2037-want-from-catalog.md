# Lesson: derive an expected count from its source, never hard-code it (#2037)
Topics: testing
A fixed "want 32" broke the live run each time an RCA was added. Count the catalog (python3 -I) and let an env var override; fail loudly if it cannot be read. Check: a test with a 3-entry and a 4-entry catalog.
