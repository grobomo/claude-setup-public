# Lesson: a test of a pinned-PATH tool must own the tools on that PATH (#4146)
Topics: testing

A test that passes because the host has a tool on the real PATH is green by luck. Set HOME to a temp dir and put a stub in its .local/bin. Prove it: HOME=$(mktemp -d) bash the_test.
