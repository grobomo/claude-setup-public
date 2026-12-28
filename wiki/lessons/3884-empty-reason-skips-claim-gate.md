# Lesson: check the expanded value inside the tool, since an empty "$VAR" argument looks like no argument and skips a gate (#3884)
Topics: testing security

`tools/approve-pr N "$WHY"` with `WHY` unset passed an empty REASON. The tool treated it like "no reason", so the claim gate (which only judges a non-empty reason) never ran and the approval went through silently.

- Rule: when an argument is optional but its presence changes which checks run, test the value after normalising (strip blanks) inside the tool, and refuse an empty one with a usage exit. Do not rely on callers quoting correctly.
- Check: a test passes `""` and `"   "` and expects the usage exit, no output file and no post.
