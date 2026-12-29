# Lesson: test a feature through the real HTTP handler with a fake gh, not by searching the source text (#1656)
Topics: comms-app

A test that greps the page JS for a string passes when the JS is broken (review of #1436). With no browser here, the server half can still run for real: start the handler on port 0 in a thread, replace `gh` with a fake that fails or succeeds, and assert on what was posted. Keep the text check only for the client wiring, and say it is only that. A mutation on the duplicate check showed which check mattered: the one in `send_comment` caught it, the one in `add()` was a second guard.
