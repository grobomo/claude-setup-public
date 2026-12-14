# Lesson: read the newest comment on a card before asking again (#354)

I re-posted a question on #354 at 16:44 with buttons (Later / Make one bot account now / Drop it). The user had already answered "Later" at 16:38. My re-ask came from a reminder, not from the thread, so I never saw the answer. The user: "I already said later, why did you not read my last message?"

Re-asking an answered question costs the user's trust and attention, which is the scarce resource here.

Check: before any `secretary say` on a card that has my open ask, run `gh issue view N --json comments` and read every comment after my last one. If the user answered, act on the answer; do not ask again.
