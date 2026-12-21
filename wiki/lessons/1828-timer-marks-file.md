# Lesson: keep timer marks in one data file so the count test never touches the real units (#1828)
Topics: systemd

A TSV of name, mark, owner lets the tool and its test run on fixtures; unlisted timers show UNMARKED instead of failing the real listing, and --strict makes that a failure.
