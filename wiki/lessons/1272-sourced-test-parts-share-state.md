# Lesson: in the sourced router test parts, a new test block goes between sequences, never inside one, and fakes it exports must be reset after it (#1272)

The router tests (`tests/test_route_cards_to_workers.sh`) source `tests/lib/route-parts/part*.sh` into one shell. Some checks are a sequence: Z24 in part4 reads state left by the P0 ticks at the end of part3. Appending the new BF tests to the end of part3 ran `reset` in the middle of that sequence and broke Z24, with no visible link.

- Put a new block before a run of tests that share state (look for a helper like `two()` and checks without `reset`).
- A fake exported inside a part (`ROUTE_STANDING_CMD`) stays for every later part; set it back to the harmless default at the end.
- A new router step that calls an outside tool needs a harmless default fake in the harness header, or older tests start running the real tool.
- Pass card JSON as `"${ARR[@]}"`, never unquoted `$(...)`: the JSON has spaces and splits into broken arguments.

How to check: run the whole file, not only the new IDs; a FAIL far from the edit is the sign.
Topics: testing shell-and-scripts
