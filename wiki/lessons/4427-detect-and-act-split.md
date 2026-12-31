# Lesson: a detector should never hold the rights to fix what it watches; give containment to a separate narrow actor with undo (#4427)
Topics: security

Why: a guard that can revert can be used to revert the wrong way, and a bad baseline makes its "fix" the harm. Split detect from act, keep every automatic action narrow and reversible, and log the proof on another host. Source: decision 0309.
