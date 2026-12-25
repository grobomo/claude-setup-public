# Lesson: test a scheduled API checker against a local fake server with a fixed clock (#2829)
Topics: testing

A stdlib http.server on a free port plus an env clock (POD_WATCH_NOW) proves alert, no-duplicate and recovery without the network. **Lesson:** test the second run too: idempotence is the usual bug.
