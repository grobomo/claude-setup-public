# Lesson: record a "done" id only after the remote side confirms the write, one id at a time (#1944)
Topics: testing workers

The release of held cards (#1924) saved every picked id before the caller cleared any hold on the hub. A hub error then left a card held but marked released, and no later pass would ever try it again.

The fix keeps the pure picker (a `record=False` flag) and lets the caller record each id right after the hub answers 200 and shows the new value. The undo path (re-hold) works the same way: an id leaves the record only after its hold is confirmed.

How to check: a fake hub that fails one write, then a mutation that records before the write; the test must fail (tests/cutover/test_release_pass.py).

Also: a switch command that writes local state first must not fail because a remote follow-up step failed. Print a note and offer a retry command, so a switch-back is never blocked.
