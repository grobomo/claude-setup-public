# claude/hide-pr-attribution

Hides the "Generated with Claude Code" line in pull
requests for one Claude user (#538). Sets
`attribution.pr` to `""` in `~/.claude/settings.json`.
The commit trailer stays. Docs:
https://code.claude.com/docs/en/settings-reference.md#attribution

Parts:

- `install-hide-pr-attribution.sh`: sets `attribution.pr` to `""` in the user's settings.
- `tests/`: the test for it (`test_hide_pr_attribution.sh`).

## First-time steps

Run as each Claude user (manager and workers):

    sh install-hide-pr-attribution.sh

Safe to re-run: if already set, the file is not
touched. Other keys are kept.

Undo: restore `settings.json.bak-hide-pr-attribution`.

Test: `bash tests/test_hide_pr_attribution.sh`.
