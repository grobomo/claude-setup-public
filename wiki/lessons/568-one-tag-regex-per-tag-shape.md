# Lesson: an issue body tag and a comment tag look alike but differ; check which regex matches before reusing it (#568)

The Done guard needed to recognise the #417 stub body that `board ensure` writes: `issue_tag() + " " + "Task line with no issue (#417)."`. I stripped the tag with `TAG_RX`, the comment tag regex next to it. The test failed: `issue_tag()` writes a bare `[L4]` for the manager, but `TAG_RX` only knows `[claude]`, `[router]`, `[L2]` and `[L1-4 service]`, so `[L4]` stayed and the body never matched. A test with the real `ensure` output (not a hand-typed body) caught it on the first run.

Check: when code must recognise text another function writes, build the test input by calling that function (here `board ensure`), and grep for the writer (`issue_tag`) before reusing a nearby regex.
