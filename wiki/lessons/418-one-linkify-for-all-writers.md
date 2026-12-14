# Lesson: one shared function for every writer (#418)

**Lesson:** a fix made inside one script (linkify in tools/secretary, #159) does not reach the other scripts that write the same kind of text. Card bodies from `board add` stayed unlinked. Move the function to a module (tools/link_paths.py) that every writer imports; do not copy it.

Gotcha: a test header that leaves LINK_REPO unset reads the real board.env of whoever runs it. Set `LINK_REPO=` in the test, and turn it on per case.

Gotcha: when a script edits a test file by text replace, `replace(..., 1)` hits the first match, which may sit above the helpers (`check`). Run the file and look for "command not found".

Check: `bash tests/test_board.sh` cases 56-59; break the linkify call in `board add` and 56 fails.
