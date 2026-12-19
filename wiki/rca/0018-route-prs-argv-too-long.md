# 0018: router stopped, PR list too big for one argument
<!-- Index: RCA 0018: router stopped, PR list too big for one argument -->

Found: 2026-12-13 05:26 CST, by me (no shadow review appeared for PR 14; `route-cards-to-workers --dry-run` showed the traceback).

## Symptom
`claude-work.log` 05:26:43: `route-prs claude2 248: rc=126 ... /usr/bin/python3: Argument list too long`, then `wake: router failed (rc 1)`. The router did nothing that tick: no shadow review, no new card, no fix runs.

## Cause chain (5 whys)
1. Why did the router stop? `tools/route-prs` failed with rc 126 (exec failed).
2. Why? It ran `python3 -c CODE W C "$J"` with all `gh pr list` JSON as one argument: 132084 bytes.
3. Why too long? Linux caps one argument at 32 pages, 131072 bytes (`MAX_ARG_STRLEN`, `man 2 execve`).
4. Why only now? The JSON grows with every PR (~40 checks each); PR 14 pushed it over.

## Why tests missed it
The route-prs tests used 1-3 tiny fake PRs. No test used realistic size.

## Fix
`tools/route-prs` pipes the JSON on stdin (`printf` builtin, no exec).

## Prevention
Test P15 in tests/test_route_cards_to_workers.sh feeds >128 KiB; the old argv version fails it. Lesson in wiki/lessons.md: data that grows over time never goes through argv.
