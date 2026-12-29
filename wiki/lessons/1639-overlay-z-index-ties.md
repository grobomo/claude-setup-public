# Lesson: equal z-index on two overlays means the later DOM node always wins, so give "last opened" a counter (#1639)
Topics: comms-app testing

The chat panel and the new issue form both had z-index 11, so the form opened behind the chat. A fixed pair order would only swap the bug. Fix: overlays start at 21, a small front(el) helper sets z-index to a rising counter on open and tap, and the always-on-top parts (?, picture views, toasts) sit at 9000+.

**Lesson:** for stacked panels, never tie z-index; lift the one the user touched last. Gotcha: raise the fixed top layer first, or the counter overtakes it.

**Lesson:** when you lift one layer (here ? to 9000), list every layer that used to sit above it (full-screen deck and note views at 20) and lift them too, or they lose their close button. Keep an existing ordering test's invariant (settings over the issue title bar) when you add a layer.
