# Lesson: key a Claude summary cache by a hash of the input, so a changed file can never serve a stale answer (#1270)

Topics: comms-app

The social secretary summary is cached per friend under `slug:hash(file)`. A new note changes the hash, so it misses the cache by itself, with no invalidation code to forget. Old entries of that friend are dropped on write, so the cache stays one per friend.

- Count the budget run before the call starts, so a crash or a failed call still counts (the Updates feed rule, #233).
- Test the cache with a fake `claude` that logs each call: "no call" is then a line count, not a guess.
