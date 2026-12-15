# Lesson: give a worker a request channel, not the credential (#567)

A tool that needs a login (the Reddit reader) worked only in the manager account's home, so every worker run failed. Copying the login to workers would widen the blast radius. Instead the worker writes a plain request in a place the router already reads (a `Reddit-query:` line in its PR body) and the router, which already holds the right account, does the work and replies in a PR comment. The worker never sees a credential.

Test gotchas found: a stub PR list that lacks the PR during setup makes the router free the route ("ended with no PR"), so later steps test nothing; and a test that passes after a mutation (here the one-PR-per-tick guard) means the scenario never reached the code. Always run the mutation, then look at why it was not caught.

Check: `bash tests/test_route_reddit_broker.sh` (14 checks), then `tools/run-mutation` on `MAX_REDDIT` and on the seen-check.
