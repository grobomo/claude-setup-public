# Lesson: two paths that hand out the same keys must share one order function (#4945)
Topics: workers board-and-github

A cap plus newest-first order starves the oldest item. The filer and p0_step each had an order rule; only one knew about user priority. Put the order in one shared function and test the user key against newer keys. See RCA 0231.
