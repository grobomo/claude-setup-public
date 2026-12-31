# Lesson: a refusal's hint is a command the caller copies, so test what it leaves behind, not only its wording (#4416)
Topics: testing comms-app

The #3393 refusal told the manager to run `secretary done ID` with no text. The manager copied it, and 77 chat requests closed with a blank note, so the user saw a bare "closed". Its test checked the hint text, not the state after the hinted command.

How to apply: when a refusal prints a fix, add a test that runs that exact fix and checks the result the user sees (here: the note names #N). See wiki/rca/0105-chat-requests-closed-blank.md.
