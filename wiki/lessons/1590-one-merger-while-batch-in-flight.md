# Lesson: a gate that refuses on any move of main needs a hold that stops every move, not only overlapping ones (#1590)
Topics: workers general

Two rules guarded the same thing with different strictness: `batch_refusal` refused on ANY move of main, while the #1549 hold only stopped serial merges sharing a file with the batch. A disjoint serial merge passed the hold and then killed the batch. When a strict gate and a hold disagree, the train never lands; make the hold at least as strict as the gate (decision 0137). Also log why a refusal happened (the last stderr line of the child), else the second cause stays invisible.
