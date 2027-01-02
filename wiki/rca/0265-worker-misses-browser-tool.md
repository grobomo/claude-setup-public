# RCA: a worker flagged "no browser" while the browser tool existed (#4849)
<!-- Index: RCA: worker misses the browser tool || fixed in #4849, part of #1728 -->

Found: 2027-01-01, planner draft dl-2ee0983c. Part of #1728.

## Symptom
A worker flagged #4811 "this host has no browser ... playwright is not installed". Its account has the image localhost/claude-browser and tools/check-comms-app-browser runs it. The flag stopped the card and cost a manager round trip.

## 5 whys
1. Why the flag? The worker looked for a browser on the host and found none.
2. Why did it not use the tool? Nothing in its prompt names it.
3. Why is it not in the prompt? Only modules/claude/role-agents/ux-walker mentions it; the worker and fix prompts (tools/route-start) never did.
4. Why did the flag reach the manager? The router treats every flag the same; only transient causes (tools/flag_retry.py) are retried.
5. Why did nothing catch it? No test ties a prompt to the tools a worker needs.

## Options (rule 7)
Reddit could not be checked (no access). Options by effort: (A) prompt pointer only; (B) A plus a machine answer to the flag; (C) a generic "tool catalogue" in every prompt. Chosen: B. C grows every prompt for one tool.

## Fix (#4849)
- tools/browser_pointer.py: one pointer text and a matcher for "no browser/playwright/JS engine" flags.
- tools/route-start: the pointer is in the worker and the fix prompt.
- tools/route-cards-to-workers: such a flag is answered once by machine (note plus worker-ok) when `podman image exists localhost/claude-browser` passes; else (or a second time) it goes to the manager with the podman output.
- tests/test_worker_browser_pointer.sh: one check per hop.

## System that prevents it
Enforced by: tests/test_worker_browser_pointer.sh
Proof signal: "no browser" flags reaching the manager while the image exists: 0
Check: bash tests/test_worker_browser_pointer.sh
