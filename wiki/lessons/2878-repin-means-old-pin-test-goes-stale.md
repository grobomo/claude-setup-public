# Lesson: changing a pinned script means re-pinning every steps file that pins it, not freezing the old one (#2878)
Topics: deploy-and-services security

- Context: wiki/queue/2740.steps pinned summarize-sudo-log.sh by sha256. Card #2878 changed the script and added 2878.steps with the new hash.
- Gotcha: my first idea was to keep the old hash in 2740.steps as history. tests/test_approval_queue.sh check 31b (#721) refuses that: every gsu-file pin must equal the script in the tree, so a steps file is a live recipe, not a log.
- Rule: grep wiki/queue/*.steps for the source path and re-pin all of them (precedent: #2872, #2809 changed old steps files the same way).
- Also: a summary under a fixed line cap needs its line budget counted before adding sections (here the hour rows went from 100 to 40 to make room for about 60 breakdown lines under the 200-line cap).
