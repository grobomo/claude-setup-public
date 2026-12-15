# Lesson: a "no other plans" guard must allow the file you stage yourself (#576)

queue-ask now stages its own plan in sudo-plans/. The old `plan` guard refused while sudo-plans/ held any .md file, so the second run would have refused because of the first run's plan. Fix: the guard takes one allowed name (the queue plan). Any other file still blocks.

Also: a function that dies on a bad input (build_plan) must run before the first side effect (creating the issue, posting), or "post nothing" is false.

Check: test 18 (other plan present -> no post) and test 17 (own plan replaced) in tests/test_approval_queue_ask.sh.
