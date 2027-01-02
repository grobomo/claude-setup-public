# Lesson: a fix at file time never heals cards already open; sweep them too (#5002)
Topics: board-and-github workers

A filer-side fix labels new cards only. Add a periodic sweep over the existing objects, idempotent, capped, with one summary log row. See RCA 0240.
