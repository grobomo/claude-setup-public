# RCA: a card asked for a live Reddit broker run no worker can do
<!-- Index: RCA: a card asked for a live Reddit broker run no worker can do || #5281, part of #1728 -->
Topics: workers

## Symptom
PR 4105 (#4601): auto-review fix 1 asked for one live run of the branch's `summarize-reddit-quarantined`. The worker answered that the reader's Python venv is missing on the worker host and the router's broker runs main's code. The PR used a fix run and waited until the manager ran it by hand (09:58 CST).

## Why (5 whys)
1. Why did the PR stall? Its Done-when named a step only the manager could do.
2. Why could the worker not do it? The quarantined reader (modules/agent-firewall/summarize-reddit-quarantined) runs only through the router broker (decision 0071), and the broker runs main's copy, never a branch.
3. Why does the broker run only main? Quarantine: a branch is untrusted code; running it next to the Reddit reader would let any PR change what the reader does.
4. Why did the card ask for it anyway? Card specs and reviews are written as if every step is a worker step; nothing lists which runs a worker cannot do.
5. Why did nothing catch it at card time? tools/file-delegate-cards files the draft text as is; it had no check on the Done-when.

## Why the system let it happen
No card-time check knew the broker's limit. The Live check section (#1139) already runs a check after merge, but no card pointed the worker to it.

## Fix
Decision 0363: the filer adds a broker note to any card that asks for a live broker run: prove it with a hermetic test plus a `## Live check:` line (#5281).

## System that prevents it
Enforced by: tools/broker_done_when.py
Proof signal: cards stalled on a live broker run: 0
Check: bash tests/test_broker_done_when.sh
