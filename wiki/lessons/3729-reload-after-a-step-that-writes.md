# Lesson: a pass that writes to the board must read it again before a later step decides from it (#3729)
Topics: workers testing

The router loaded cards-json once per pass. A split that filed a card left that list stale, so assign could not give the new card to the idle p0-standby worker until the next pass. Count the writes, reload only when there were any (no extra board call on a quiet pass), and keep the first list when the reload fails, so a flaky board never costs the whole pass. A test stub that answers differently from its second call proves the reload happens in the same pass.
