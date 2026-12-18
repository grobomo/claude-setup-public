# Lesson: a "never starve" cap needs its own wait clock; a card's last-update time is not how long it has waited (#1243)

Topics: workers testing

The First rule (plan label-processes item 5) lets a process card jump the queue, but never past an ordinary card that has waited 2 h. The board JSON only has `updated`, which any comment or label change resets, so it cannot say how long a card sat in Queued. The router now keeps its own first-seen time per offerable Queued card in `STATE/queued-seen.json`, the same pattern as `untriaged-seen.json`.

- Reuse: any age rule ("waited N h") should read a first-seen time the deciding code owns, not a field another tool keeps touching.
- Gotcha: a card new to the file starts "now", so after a state reset the cap begins again from zero. Fine for a 2 h cap; say so in the code.
- Check: `tests/test_route_cards_to_workers.sh` SF3 seeds an old first-seen time and the ordinary card wins.
