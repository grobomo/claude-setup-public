# Lesson: rewrite private paths only in the posted copy, after the gate read the real one (#4483)
Topics: security board-and-github

A poster that checks evidence and publishes text has two readers: the gate needs the absolute path to open the file, the public needs no home dir. Run the gate on the real text, then post `public_text.tilde(text)` and refuse if `holds_home` is still true. Rewriting before the gate breaks the proof; not rewriting leaks the user name. Also: a tool that calls `gh` directly skips every check the secretary has, so a shared helper beats a check in one poster. And the user that posted may not be you: the fixer takes `--home DIR` (the manager's home was not the worker's).
