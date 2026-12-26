# Lesson: a queued review verdict must re-check the commit it reviewed at send time, not only at queue time (#3321)
Topics: workers board-and-github

A send-back waits in the outbox until the relay runs. If the worker pushes in between, the verdict is about an old head and sends the worker to fix code that is already fixed. The relay now compares the SHA named on line 1 with the PR head and holds the row (dead plus a local alert) when they differ. An unreadable head keeps the row live, so a network blip never loses or misposts a verdict. Part of #1728.
