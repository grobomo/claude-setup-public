# Lesson: build the secretary target as OWNER/NAME#N once, at the entry point, never a bare #N (#1286)

Topics: workers testing

L2 dispatch passed a bare `#N` to the secretary. When the secretary also holds an item with that number in another repo it refuses ("is ambiguous", #761), so the card got no Brief and no label and never routed. `main()` now always builds `ref = OWNER/NAME#N`.

- Changing a value that is also written to a log changes every reader of that log: `triaged_refs` keyed on the bare `#N`, so the first test run showed 4 failures (a re-triage loop in the making). It now keys on the number after the last `#`, so old and new log lines match.
- Check: the fake secretary logs its argv; assert no call has a bare `#N` target.
