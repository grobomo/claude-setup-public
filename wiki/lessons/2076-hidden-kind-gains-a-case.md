# Lesson: when a hidden row kind gains a case that needs action, store the reason in the row and let the reader show only those rows (#2076)
Topics: board-and-github shell-and-scripts

Before #2017 a "done" flag row meant nothing to do, so the Stop hook hid all of them. #2017 made a refused DONE ALREADY stay with the manager, but the hook still hid the row, so three cards sat 30-40 min unseen. Fix: the router saves the claim-gate refusal in the row (`refused`), and the hook shows done rows only when that field is set. Kind stays "done", so other readers keep working.

Check: when you change what a state means, grep every reader of that state (here `new_flags`) in the same change.
