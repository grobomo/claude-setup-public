# Lesson: a background thread that calls shared code needs its own try/except (#794)

A step question starts a receptionist turn in a daemon thread. In the first test run the thread died with a traceback (the test server had no wiki dir) and the only sign was a missing badge: nothing answered the HTTP request that started it. Wrap the whole call in the thread, log one line, return. Also give a test server every dir the shared code touches (WIKI_MD here), and when a test "continues a thread" check which card the step belongs to (GS21 first used a step of another card, so nothing was resumed).

Check: `bash modules/comms-app/tests/test_gsu_review.sh` (GS15-GS22).
