# Lesson: a `claude -p` job that reads "the newest transcript" must pass --no-session-persistence, or it reads itself next time (#545)

The task-line timer picks the newest `*.jsonl` in the manager's transcript folder and asks Haiku about it. A `claude -p` call saves its own session there by default, so the next run would find the Haiku call's transcript as "newest" and summarize that instead of the manager. `claude --help` lists `--no-session-persistence` ("Don't save sessions to disk"). The same trap hits any job that picks the newest transcript (session-state, watchdogs) while other `claude -p` jobs run under the same user.

Second point from the same card: when a model rewrites a line a person set, compare the key (here the card number), not the text. Haiku's phrase almost never matches the manager's words, so "write if different" would replace the manager's line every 5 minutes for the same card.

Check: the test greps the fake claude's arguments for `--no-session-persistence`; removing it is a caught mutant.
