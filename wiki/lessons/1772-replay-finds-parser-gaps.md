# Lesson: replaying the old hooks' own test cases against a rewrite finds gaps no new fixture would (#1772)
Topics: testing shell-and-scripts

The new policy table passed every fixture written for it. Feeding it the 72 cases from the old hooks' test files, with the old hooks as the oracle, showed 4 commands the old hooks denied and the table allowed: quoted arguments are blanked by the splitter and split the command. Shadow mode made this safe to measure: it allows, logs "would deny: ROW", and the replay reads the log.

Check: `python3 -I tests/hooks/test_replay.py`. A diff must sit in tests/hooks/accepted-diffs.json with a reason, and a listed diff that stops happening fails too, so the list cannot rot. Gotcha: a shadow-mode test must also prove enforce mode still blocks, or "shadow" can silently be the only mode.
