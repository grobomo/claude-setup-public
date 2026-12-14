# Lesson: when a tag joins a line others parse by suffix, keep the old tag last; and an LLM rule cannot be unit-tested (#297)

`tools/board list` lines end in `{worker-ok}` and the Stop hook tests `endswith("{worker-ok}")`. The new owner tag `{claude2}` therefore goes BEFORE it, and `snapshot_set` strips any trailing `{word}` group, not just one known tag. Parsers that read only the `#N [column]` prefix (comms-app) were unaffected: I proved it by adding the tags to an existing comms test line.

The stop rules are read by an LLM judge, so "rule fires / does not fire" cannot run in CI. Test the parts that are code (the tags in the snapshot) and add a text check that the rule names the tag; say plainly in the PR that the judge itself was not exercised.

Check: `bash tests/test_board_rank.sh` (BR5). Hook tests: run them detached (`setsid -f`), because the hook skips itself under `claude -p` and every block test fails there.
