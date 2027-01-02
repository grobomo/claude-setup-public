# Lesson: a per-card external call in a loop over the board needs a cache across ticks and a budget, and a test that counts the calls (#5253)
Topics: workers testing

A 3-card test with an instant fake hides an O(cards) gh loop: on 400 cards it cost about 500 s a tick (RCA 0245). Key a disk cache on the card's "updated" time, cap new reads per tick, and test the read count on a 400-card fake board, not the wall time alone.
