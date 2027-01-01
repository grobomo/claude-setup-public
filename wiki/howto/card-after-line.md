# Card specs: "After:" line holds a card until its dependency is done (#1336)
<!-- Index: Card spec "After:" line holds a card until done (#1336) -->

A card spec (the "Plan:" body a worker reads) may say it can only start after another card or PR. Write that as its own line:

```
After: #1290, PR 1044
```

- The line starts with `After:` (any case). Every `#N` (a card) and `PR N` / `PR #N` (a PR in the public repo) after it counts.
- Each router tick, tools/unblock-cards checks every Queued card without the `blocked` label. If any ref is not done, it runs `board block N "After: REFS"` once, and the card is not started.
- Done means the same as for `Blocked:`: a PR merged or closed; a card closed, or in Verify or Done.
- When all refs are done, the normal unblock step lifts the label (it reads the "Blocked: After: ..." comment the block posted) and the card routes.
- Early lift (#4582, RCA 0133): an After: hold also ends while refs are open, when every open ref is a PR, the card has its own open PR, and that PR shares no file with the open blocker PRs (shared index files such as wiki/README.md and tools/local-tests.d/*.conf do not count). The note says "Unblocked: REFS still open, but this card's own PR shares no file with them." Any doubt (an open card ref, an unknown PR, a file list of 100 that may be cut) keeps the hold.
- A lookup error holds the card for that tick only (fail closed), with one log line "#N: held (...)".
- The card list comes from the router's copy `STATE_DIR/cards-json-cache.json` when it is under 90 s old (`UNBLOCK_CACHE_MAX_S`), else from the board; if the board read fails, a copy under 600 s (`UNBLOCK_STALE_MAX_S`) is used (#3810). With no usable list, every Queued card is held for that tick: "after: held all Queued cards (board unreadable)", exit 1 (#3803).
- Load (#1374): a card body is read (REST, not GraphQL) only when the card's `updated` time changed since the last tick; the After: text is cached in `~/.local/state/claude-setup/unblock-after.json`.
- Check: `tools/route-cards-to-workers --dry-run` prints "#N: would block (After: ...)" for such a card.

Why: #1314 and #1315 said "start after X" in prose; both were routed and two workers spent a run finding out and flagging. Prose is not machine-readable; one fixed line is.
