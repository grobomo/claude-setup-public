# Lesson: a parts test reads the first backticked text of a bullet as a file name, so a command with arguments there fails as stale (#2509)
Topics: testing wiki-and-docs

The README parts tests (#2422) take the first `` `...` `` of each `- ` line and word-split it. A bullet such as `` - `tool ask [OWNER/NAME]#N`: ... `` turns into three "stale" names. Put a usage example after a plain word ("- Delegated ticket, `tool ask ...`:") and keep a backticked head only for a real tracked file.
