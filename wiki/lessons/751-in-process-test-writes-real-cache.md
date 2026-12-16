# Lesson: a test that never sets GH still writes the real state dir (#751)

`tools/gh_limit.py` turns its state (call log, block file, board's shared cards copy) off only when a test swaps `GH` and sets no `GH_LIMIT_DIR`. `tests/test_board_rank.sh` loads `tools/board` in-process and fakes `project_query`, so it never sets `GH`: state stays on, at the real path. Harmless while only `cards-json` used the copy and that test had no second call; once `list` used it too (#751), the first run wrote fake cards to `~/.local/state/claude-setup/gh-limit/` and the next test step read them back (BR3 to BR6 failed). The file was removed at once; it would have expired in 30 s, but anything reading it in that window would have seen fake cards.

- A test that touches code with a cache must point the cache at its temp dir (`GH_LIMIT_DIR=$T/...`) or turn it off (`BOARD_CARDS_TTL=0`), even when it fakes gh some other way.
- Odd failures right after adding a cache read: look for a file the previous step wrote.

Check: `ls -l --time-style=+%T ~/.local/state/claude-setup/gh-limit/` before and after a test run: no new or newer file.
