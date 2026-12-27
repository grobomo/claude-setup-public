# Lesson: on a phone, Enter must add a line; only a Send button sends (#3528)
Topics: comms-app

A phone keyboard has no Shift, so "Enter sends" makes multi-line messages impossible. Give the message box a Send button only, and make each message addressable (stable id m1, m2, ... in page order) so a link can scroll to it. The browser part could not run on the worker host (no browser); the static check and a mutation cover the handler.

**Lesson:** a global `function history(){}` in a classic script replaces `window.history`, so `window.history.replaceState` throws. `window.` does not help. Never name a global function after a browser global (history, location, name, status, event); the CI browser case caught it.
