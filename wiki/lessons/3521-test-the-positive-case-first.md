# Lesson: a "no line" test passes on a usage error, so pair it with a positive case (#3521)
Topics: workers testing

My first test run showed 4 of 5 cases passing while the tool only printed its usage text: every "quiet" check is true on junk output. Always run the case that must fire first, and only trust the quiet cases once it passes.
