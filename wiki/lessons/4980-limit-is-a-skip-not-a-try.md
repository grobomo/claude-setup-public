# Lesson: an API limit is a skip, not a counted try (#4980)
Topics: workers shell-and-scripts

A retry counter that counts rate-limit errors kills good work: 12 delegate keys went dead because the GraphQL limit failed 5 adds in a row. A limit says nothing about the key. Stop the run, log nothing against the key, retry next run. Same for queues: a producer needs backpressure (hold new work when pending is over a cap) or "filed" passes for "done" and the backlog grows unseen.

Check: tests/test_delegate_funnel.sh.
