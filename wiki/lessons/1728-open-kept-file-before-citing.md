# Lesson: open a kept file before citing it: it can hold a failed run (#1728)
Topics: board-and-github wiki-and-docs
<!-- Index: Lesson: open a kept file before citing it (#1728) -->

`tools/keep-output` saves a command and its output, then prints the file path. The path is printed even when the command failed. A path is not proof that the command worked.

Two kept files from the same check:
- Failed run: the file held `line 11: .../.local/bin/claude: No such file or directory` and `exit: 127`. Citing it as "claude works" would be false.
- Good run: the file held `2.1.332 (Claude Code)` and `exit: 0`.

Both paths look the same. Only the content tells them apart.

Rule: open the kept file and read it (output and the last `exit:` line) before quoting it in a post. Cite it only if it shows what the post claims.

Check: `tail -3 FILE` shows the `exit:` line; 0 is a pass.
