# Lesson: an estimate learned from samples must sample only what it predicts, once per event (#702)

The #660 admission gate learned "how much RAM does one worker need" from the p95 of `memory.peak` of every user slice. The manager slice (about 1.9 GB, no limit) and the admin user were in the samples, so the gate asked for 1934 MB per worker and would have blocked all work with 0 workers running. Worker slices peak at 450-590 MB under a 600 MB memory.max.

Two more traps in the same code: `memory.peak` is a high-water mark (it only rises while the slice lives), so reading it every tick stores the same number again and again, and one long run fills the whole sample window. And a slice with a memory.max can never need more than that, so the estimate should be capped there.

Fix: filter samples to the predicted population (worker account slices), store a value only when it changed, cap at the hard limit, and drop state written under the old rule (a version field) instead of letting bad samples age out.

Check: for any learned estimate, ask "which things are in my samples, and how many samples does one event produce?" A test with one outsider holding a huge value and several identical ticks answers both.
