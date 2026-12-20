# Scrolling in Claude Code
<!-- Index: Scrolling in Claude Code -->

Source: https://code.claude.com/docs/en/fullscreen (read 2026-12-05).

## Symptom

Scrolling the terminal shows commands from before Claude started, not the conversation.

## Why

In fullscreen mode, Claude Code draws on the terminal's "alternate screen" (like `vim` and
`less`), so the conversation is not in the terminal's own scrollback. Check the mode with `/tui`.

## Keys (fullscreen mode)

| Key | Action |
|---|---|
| `PgUp` / `PgDn` | Scroll half a screen |
| `Ctrl+Home` / `Ctrl+End` | Start / end of conversation |
| `Ctrl+o` | Open transcript view (`q`, `Esc`, or `Ctrl+o` to close) |

In transcript view (less-like):
`Space` / `b` page, `j` / `k` line, `g` / `G` top / bottom, `/` search, `{` / `}` jump
between prompts, `[` copy the conversation into terminal scrollback, `?` help.

## Alternative

`/tui default` switches to the classic renderer, which uses normal terminal scrollback.
`/tui fullscreen` switches back.

## Garbled scrollback in the classic renderer (card #53)

Symptom: scrolling back shows missing lines, or old parts of the
conversation where newer text should be.

### Cause (known upstream bug)
The default ("classic") renderer writes the conversation into the
terminal's own scrollback. On every resize it redraws, and copies of
old frames leak into that scrollback. On a phone, the on-screen
keyboard opening or closing is a resize, so it happens often.
Many reports, e.g.:
- https://claudeissues.com/issue/53248-bug-scrollback-duplication-on-terminal-resize-bisected-to-2-1-101-still-present
- https://claudeissues.com/issue/52309-terminal-resize-causes-duplicated-corrupted-output-in-tmux-regression-in-2-1-116
- https://claudeissues.com/issue/46834-tui-relayouts-sigwinch-permission-mode-toggle-spill-entire-transcript-into-scrol
(mirrors of anthropics/claude-code GitHub issues). tmux is not the
cause: it was seen outside tmux too (user report, 2026-12-06).

### Fix to try: fullscreen renderer
Docs: https://code.claude.com/docs/en/fullscreen
- Switch: type `/tui fullscreen` (saved as the `tui` setting,
  Claude restarts into it). Undo: `/tui default`.
- It draws on the alternate screen (like vim) and keeps the
  conversation out of native scrollback, so resizes have nothing to
  leak. Users report it removes the glitch (community, not docs).
- Docs caveats: research preview; tmux up to 3.6 lacks synchronized
  output, so some flicker is possible; tmux scrollback/search no
  longer see the conversation.

Status: not reproduced on the server (a second Claude does not fit
in RAM); waiting for the user to try `/tui fullscreen`.

### User finding (2026-12-07)
Fullscreen scrolling was too slow compared with swiping, so the user
stays on the classic renderer. There, Ctrl+o (transcript mode) shows
the missing lines: it redraws from Claude's own copy of the
conversation, while swiping shows the terminal's copy, which resizes
corrupt. Workaround: classic + Ctrl+o when lines look wrong.
Slowness: swap was full (512/512 MB, `free -m`); more RAM should help
speed, not necessarily the garbling.
