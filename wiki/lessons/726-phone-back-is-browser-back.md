# Lesson: a phone's Back gesture is browser Back, so a one-page app whose sheets add no history entries leaves the app on Back (#726)

Card #726: "Back stops working when viewing an issue from the History page". In Chromium the on-screen Back buttons (the top-left `<` and the bottom `< Back`) did close the issue and show History. What failed was the phone's own Back (the side swipe on Android, the edge swipe on iOS). That is browser Back, and the comms app never called `history.pushState`, so the page had one history entry: Back left the app (in the test it landed on `about:blank`). From History there was no on-screen way back at all, so the swipe was the only Back the user had, and it never worked.

Fix: one history entry per open step (History view, issue sheet, each issue opened from a link inside an issue, #168). The entry's state holds the step count (`{cd: N}`). A `popstate` closes steps until the count equals the entry's `cd`. On-screen closes stay instant, as before, and then trim the extra entries with `history.go(-k)`.

Gotchas:
- `history.go()` is async. Two trims in one tick (the title tap closes History and the sheet) would both count from the old position. Fix: a "trim in flight" flag; the trim's own `popstate` only re-syncs, then trims the rest.
- A reload keeps `history.state`. Clear a stale state on load, or the first sync would jump back several entries.
- Push only from a tap handler. Chrome's Back button skips entries a page added without a user activation, and then `popstate` never fires ([Chromium: history manipulation intervention](https://chromium.googlesource.com/chromium/src/+/127.0.6533.99/docs/history_manipulation_intervention.md)). So the `popstate` handler closes steps but never pushes new ones.

**Lesson:** when a phone user says "Back does not work", test browser Back (`page.go_back()` in Playwright), not only the app's Back buttons. Every view or sheet the user thinks of as a page needs its own history entry.

Check: in `modules/comms-app/tests/take-screenshots.py`, the #726 block opens an issue from History, calls `page.go_back()` twice, and expects History, then the list, with the URL still the app.
