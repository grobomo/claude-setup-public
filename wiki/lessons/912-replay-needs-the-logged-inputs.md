# Lesson: tune a gate from its own log, and log the numbers you will need to replay it (#912)

- A worker account cannot read the router account's state dir, so the data card could not be answered by the worker. Ship the analysis as a tool (`--by-reason`, `--what-if`) and let the data owner run it, instead of guessing thresholds.
- The shadow log keeps only the first failing rule with its number. That is enough to replay one rule at a time, but a freed start may hit the next rule: report such a replay as an upper bound, never as the new truth.
- A hold with no number in its reason (learned ceiling, count) cannot be replayed. If a rule needs tuning later, log its inputs first.
- Test a replay with a fixture whose rows have known numbers, and mutate each rule's comparison to prove the test notices.
