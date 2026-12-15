# Lesson: free-text CLIs must reject option-looking args

`tools/doing` takes a free-text phrase. `tools/doing --help` used to set the task line to "--help": the typo became data (#487).

- A CLI whose arguments are free text cannot tell a mistyped option from content. Rule: reject any first argument starting with "-" (exit 2) and answer -h/--help with usage, with no side effects.
- Gotcha: when --help prints the script's own header, bound the range by the comment lines (`^#`), not by a later code marker, or code leaks into the usage text.
- Check: `tools/doing --help` shows only comments; `tools/doing -x` exits 2 and writes nothing. Both are in tests/test_doing.sh.
