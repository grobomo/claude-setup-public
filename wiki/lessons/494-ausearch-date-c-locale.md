# Lesson: ausearch reads -ts in the locale's date format; under gsu (C locale) that is MM/DD/YY only (#494)

A root script for the gsu batch had to pass "since 2026-12-01" to `ausearch -ts`. gsu runs steps with a clean environment (`LANG=C.UTF-8`, see `run_one` in claude-sudo-window.sh). Tried on a scratch log (`ausearch -if FILE`, no root needed, audit 4.2.1, 2026-12-14):

- `-ts 12/01/2026` -> "Error parsing start date", exit 1.
- `-ts 2026-12-01` -> "Invalid start date ... Month, Day, and Year are required", exit 1.
- `-ts 12/01/26` -> works.

Two more traps from the same test:
- "No matches" is exit 1 too. Without `-r` ausearch writes `<no matches>` to stderr, so a script can tell "nothing found" from a real error. With `-r` it writes nothing, and the two look the same.
- Any test of a date parser on a 1-record file needs a timestamp well inside the range: `1796000000` is 2026-11-30 in UTC, not December.

So: take an ISO date (easy to review), convert it inside the script, force `LC_ALL=C`, and test "no matches" and "error" separately.

Check: `ausearch -if EMPTYFILE -m avc -ts 12/01/26; echo $?` prints `<no matches>` on stderr and 1.
