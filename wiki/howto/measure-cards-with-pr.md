# Measure cards started per hour that became a PR
<!-- Index: Measure cards with a PR || tools/measure-cards-with-pr, supply per hour (#1726) -->

Part of #1420. The merge-rate report found that supply is the limit: cards must become PRs, not only sit in Now.

Run: `tools/measure-cards-with-pr --hours 24 --within 2`

It reads the start log `card-starts.jsonl` in the state dir (one row `{"t": epoch, "card": N}` per move to Now; the board is private, so this log is the source) and `gh pr list` (a PR counts for card N when its title starts with `#N` and it was created within 2 h after the start). Output is JSON: per hour `started`, `with_pr`, `open` (younger than the window, may still get a PR), and the totals and `share` = with_pr / (started - open). `null` means missing log or gh failure, never a false 0.

Open item: nothing writes `card-starts.jsonl` yet. A follow-up card should append one row in `tools/route-act` (action `now`). Until then the tool prints `null`.

Test: `bash tests/test_measure_cards_with_pr.sh`.
