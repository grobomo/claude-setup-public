# Lesson: give every overlay one shared lock with keys, not copied lock code (#4521)
Topics: comms-app ux

Four overlays each copied "save scrollY, fix the body" by hand, and the chat panel never got it. One `lockPage(key)`/`unlockPage(key)` pair holds the page fixed while any key is held, so closing one overlay over another keeps the lock. **Lesson:** a static test that looks only for the unlock call passes when the lock call is dropped; match the lock call on its own (a mutation showed it).
