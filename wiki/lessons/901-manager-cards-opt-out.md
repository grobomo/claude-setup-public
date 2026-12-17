# Lesson: cards a manager tool creates must opt out of routing (#901)

Since opt-out routing (#838) an unlabelled Queued card belongs to workers. `board ensure` (used by `tools/doing "phrase"` in scheduled manager runs) made unlabelled cards, so `doing` refused its own card (#900: "queued for workers; use --take") and the router could hand it to a worker.

**Lesson:** every code path that creates a card for the manager must add the `manager` label at creation. When a default flips (opt-in to opt-out), grep every creator of the thing, not only the one that broke.

**Lesson:** decide "who is calling" the way the sibling tool does (CLAUDE_AGENT, else login; claude2..9 are workers), so two tools never disagree.

Test: E2b/E2c/E2d in tests/test_board.sh; mutating `labels=mine` fails two checks.
