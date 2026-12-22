# Lesson: a tool that files a card must know about an active P0 or the card waits (#2055)
Topics: workers board-and-github

<!-- Index: Lesson 2055: cards filed during a P0 need p0-of-N || check-main-red -->

Under a P0 the router starts only card N and p0-of-N cards (#382), so any tool that files a worker card (here tools/check-main-red, cards 2028 and 2053) must read the same STATE_DIR/P0 file and add the label, or the card sits untaken for hours. A tool that fixes the filing path must also heal cards already filed. Test both with a stub gh, and mutate the P0 lookup to prove the test notices.
