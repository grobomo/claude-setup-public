# Lesson: a status chip must read the same state the router uses (#544)

Card #544 planned a grey "released" chip, fed by the P0-release files. Since #555 the router ignores those files and no longer writes them, so the chip would have read dead state and shown a status the router never acts on. We dropped it; the existing "P0 standby, idle since" line already covers an idle worker.

A display that reads a different source than the decision logic will drift from it: it looks right in tests (they seed the old files) and wrong live.

Source: PR #380 (card #544), plan vs. deviation note; #555 (router stops using P0-release files).

Check: before adding a chip or status line, grep the router for the file or field it reads. If the router does not read it, the chip must not either.
