# Lesson: a third-party reader that scopes every search to a subreddit cannot search r/all, so refuse it with a reason (#3047)
Topics: workers
<!-- Index: Reader cannot search r/all || broker answers with a reason (#3047) -->

The reader puts subreddit:NAME into every search, so r/all finds nothing and looks like "no results". Decision (0069): do not patch the third-party reader; the router (reddit_ask) and the wrapper (`search all`) refuse and say what to do. The router posts the reason like any summary, so the merge hold (decision 0217) clears.

**Lesson:** when a tool cannot do a case, answer with a reason that names the fix, not an empty result. Test that the fake reader is not called.
