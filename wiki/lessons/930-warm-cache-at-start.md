# Lesson: warm a cache at start, or a deploy makes the first page slow

**Lesson:** a cache that starts empty makes the first request after every restart pay the full cost (here ~7 s of GitHub reads). A UX check that runs right after a deploy then fails with "no rows". Fill the cache in a background thread at start. Source: #930, #920.
