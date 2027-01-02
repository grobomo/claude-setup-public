# Lesson: a Done-when must name a run the worker can do; a run only main can do becomes a test plus a Live check (#5281)
Topics: workers

A quarantined tool that runs only main's code (the Reddit broker) cannot prove a branch. Pin the changed line with a hermetic test and put the live run in `## Live check:` so it runs after the merge. tools/broker_done_when.py adds this note at card time. See RCA 0263, decision 0363.
