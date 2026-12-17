# Lesson: a rare slow page is usually a side cache that expires inside the request; check every cache the handler touches (#947)

Opening a card in the comms app sometimes took up to 30 s. The main read (the issue and its comments) was cached and small. The spikes came from two side reads in the same request: the board's Verify/Parked/Done columns (a `board list` run of up to 20 s, rebuilt every 10 min) and the GitHub quota check (one more gh call a minute). Whoever opened a card at the wrong moment waited for them. The issue read and its first comment page also ran one after the other.

- List every blocking call a handler makes, including the ones hidden in helpers (`board(full=True)`, `issue_ttl()`). A TTL cache rebuilt inline makes one unlucky user wait the whole rebuild.
- Same fix as #920: serve the stale copy, rebuild once in the background (single flight), wait only when there is no copy at all.
- A speed test needs no real network: stub each call with a fixed sleep and assert a budget a little over the expected round trips. A serial regression or an inline rebuild then fails it every time, not "sometimes on CI".
- Check: `python3 -I modules/comms-app/tests/test_issue_load_speed.py`; run the board build inline (`if True:` in `other_columns`) and S1 fails.
