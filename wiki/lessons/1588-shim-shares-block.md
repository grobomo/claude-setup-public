# Lesson: a back-off only helps if every caller path reads and writes the same block mark (#1588)
Topics: board-and-github

Only callers using gh_limit.run honored the shared blocked-until file; raw `gh` calls through tools/gh-shim ignored it and kept hitting GitHub during a secondary limit. GitHub docs (REST rate limits, secondary limits): on 403/429 wait retry-after, else until x-ratelimit-reset when remaining is 0, else at least a minute, then back off exponentially; concurrency limit is 100 requests, far above this fleet, so no cap was added.
