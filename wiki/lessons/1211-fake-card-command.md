# Lesson: give a tool one env var per outside effect, with subcommands, so a test can fake list and add together (#1211)

run-live-checks needs to ask "is a card open?" and "file one". One CARD_CMD with `list` and `add` keeps the fake small and lets the rerun test prove dedupe. Gotcha: backticks inside a single-quoted chk string are run by eval; avoid them in test patterns.
