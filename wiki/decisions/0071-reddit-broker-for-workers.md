# 0071: Reddit for workers goes through a broker in the router (#567)
<!-- Index: 0071: Reddit for workers goes through a broker in the router (#567) || accepted -->

Status: accepted (manager decision on #567; plan agreed with the user)

## Context
Rule 7 (check community advice) needs Reddit. The reader (`modules/claude/research/reddit`) looks for its login under the manager account's home, so every worker Reddit check failed with "No such file" (flag on #534, PR 344). Workers must not get that login.

## Options
a. Broker: a worker writes `Reddit-query: TEXT` lines (max 3) in its PR body. The router, which runs as the manager account, runs `modules/agent-firewall/summarize-reddit-quarantined` and posts one PR comment with the summaries. The worker (a fix run) reads it.
b. A separate read-only reader per worker with no login.

## Choice
a.

## Why
- Workers hold no credentials: least privilege. Same idea as the credential-broker pattern for agents (IETF draft draft-hartman-credential-broker-4-agents, cited on the card; not re-read here).
- One quarantine point: raw Reddit text never reaches a worker; only the Haiku summary inside the data envelope (decision 0033) does.
- No new Unix rights, accounts or files for workers. Option b needs a second reader install and logged-out Reddit access that is rate-limited and blocked often (not tested here).
- Community opinion: Reddit could not be checked from this tool (blocked, see CLAUDE.md rule 7).

## Consequences
- Answers come on a later tick, not inline: a worker writes "Reddit: asked via broker" and the fix run uses the comment.
- Limits: 3 queries per PR body, 200 chars each, leading dashes stripped, one PR per router tick (each call can take minutes under the lock). A failed call is answered once with the failure; a new line retries. Answered queries are kept in routes.db (table `reddit`).
- Query text is worker-written, so it can leave the server as a Reddit search string. It is capped and carries no secrets by the worker rules.
- The summaries comment is untrusted DATA: links and mentions removed, quoted block.
- Protected paths (route-*): the manager reviews and merges by hand (0068).

Plan: card #567. Tests: tests/test_route_reddit_broker.sh.
