# Lesson: undo a mutation from a saved copy, never with git checkout of an uncommitted file (#4783)
Topics: testing shell-and-scripts

While proving the ask gate's test catches a broken hook, I mutated keep-working-on-stop.py and then ran `git checkout FILE` to undo it. The file's real change was not committed yet, so checkout threw away the wiring too; only a later test run would have shown it.

- Save the file first (`cp F /tmp/F.bak`), mutate, test, then `cp /tmp/F.bak F`. Or commit the real change before the mutation.
- After undoing, run the test again: it must pass, which also proves the undo worked.
