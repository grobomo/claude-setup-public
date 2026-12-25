# Lesson: when a new steps file re-pins a script, the old steps test must stop demanding the live hash (#2878)
Topics: deploy-and-services security

- Context: wiki/queue/2740.steps pinned summarize-sudo-log.sh by sha256, and tests/test_queue_2740_steps.sh checked that pin against the script on the branch. Card #2878 changed the script and added 2878.steps with the new hash.
- Gotcha: the old test then fails on every branch, though nothing is wrong: the old steps file is history (it already ran with its own copy).
- Fix: the old test keeps its own hash as a fixed value once a newer steps file pins the same source, and only the newest steps file must match the live script.
- Also: a summary meant for a fixed line cap needs its line budget counted before adding sections (here the hour rows went from 100 to 40 to make room for about 60 breakdown lines under the 200-line cap).
