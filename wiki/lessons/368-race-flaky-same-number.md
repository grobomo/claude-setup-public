# Lesson: a flaky test that always fails with the same number is a race between two fixed states, not noise (#368)

The comms-app CI check "#257 nothing unread: not at the bottom" went red on some runs, always with exactly `[413, 3, '8146']`. Retrying would have hidden it. Random timing noise gives random numbers; one exact number means two orders of events, each fully deterministic.

How it was found without a local browser: a throwaway commit logged every `scrollTop` set on the box plus its sizes, and the final sizes (CI as the lab, via a draft PR since the token cannot dispatch workflows). The log showed the issue data drawn at 96 ms while the header height variable `--hh` was still unset (fallback 2.6em = 44.2 px). `top.js` set it to 52 px later; the box shrank 8 px and 3 px of content now overflowed, so "scrolled to the bottom" was no longer true.

Fix: hold the position until the reader touches the thread, and re-apply it when the box resizes (`ResizeObserver`), instead of scrolling once. The test now forces the late resize every run (sets `--hh` to 90 px after the open), so it checks the bad order deterministically instead of by luck.

Check: when a flaky failure repeats a fixed value, log the state at the moment of the action and at the end, and look for which input differs between the two. Then make the test force the bad order.
