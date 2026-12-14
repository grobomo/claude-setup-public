# Lesson: refuse options placed after the target (#406)

`secretary say "#405" --no-ask -F path` posted the literal text "--no-ask -F path" on the user's issue. The parser only looked for options before `#N`; everything after it was treated as the message. The user saw a comment that looked like a terminal command.

Fix: after `#N`, text that starts with `--`, or `-F` with anything but one file, is refused (exit 2) with a message saying where the options go. Nothing is queued.

Check: `secretary say '#9' --no-ask -F f` exits 2 and the outbox gains no row (tests/test_secretary_say.sh F1, F2).
