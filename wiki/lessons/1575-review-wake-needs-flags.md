# Lesson: a "needs review" list must drop every state where the next step is not the reviewer's, not only the approved one (#1575)
Topics: router

A PR sent back (no push since) waits for its worker, and a PR with a protected OK waits for a hand merge; both still woke the manager every tick after #1559. Compute such states once at the data source (route-prs `sent_back`, `ok_head`) and test each one, plus the way back in (a push).
