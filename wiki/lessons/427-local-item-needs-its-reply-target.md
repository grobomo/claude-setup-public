# Lesson: a local queue item made on behalf of an issue must carry that issue, or its reply goes nowhere (#427)

The todo app's Focus button queues a local secretary item (kind `focus`, issue 0) for the manager. Local items post nothing on `secretary done`, so the manager's "on it" never reached the focused issue: the user tapped Focus on an issue and saw no update there. Fix: the item title names the target (`Focus OWNER/NAME#N now`) and `done` on a focus item resolves it and queues the reply for that issue. The target is resolved at `done` time only, not stored as the item's issue, because a non-zero issue changes queue merging and display for every other command. The app also writes its own repo into the title, since its repo setting (COMMS_REPO) can differ from the secretary's default repo.

Check: for every "local" or "internal" item a user action creates, ask "where does the answer to this go?" and test that `done` with a text queues exactly one reply on that issue.
