<!-- Index: runner/roles README || the five role JSON files and how to add a role (#2456) -->
# Runner roles

One JSON file per role: the limits and `claude -p` flags the runner uses for a task of that role (#1771). Numbers listed under `unmeasured` are guesses until the Phase 0 spike measures them. Plan: [wiki/plans/rebuild-phase-4.md](../../../wiki/plans/rebuild-phase-4.md).

- `builder.json`: writes code (Bash, Read, Edit, Write, Grep, Glob); 2G memory, 1 h limit.
- `planner.json`: reads cards and the wiki, files cards, no code edits (#1808).
- `reporter.json`: report runs; code-only reports need no model (#1806).
- `reviewer.json`: read-only; writes a verdict to the hub, never to GitHub (#1807).
- `secretary.json`: light helper role; 1G memory, 15 min limit.

## Add a role

1. Copy the closest file: `cp builder.json NAME.json`.
2. Set `"role"` to NAME, edit the limits and the `diet` tool list. Keep a `note` saying why.
3. Check it parses:

```
python3 -m json.tool NAME.json
```

4. Run `python3 -I tests/runner/test_dispatch.py` from the repo root. It works if it prints no failure.
5. Add the file to the list above.
