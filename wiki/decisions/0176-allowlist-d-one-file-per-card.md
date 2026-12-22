# 0176 Approval allowlist: one file per card in allowlist.d (#2172)
<!-- Index: 0176 Approval allowlist.d || accepted, cites 0065 -->
Topics: security

Status: accepted 2026-12-22. Supersedes nothing; same idea as 0065.

## Context
Every gsu PR appended a block to `wiki/queue/allowlist.txt`, so two open gsu PRs conflicted once one merged (PR 1876 and 1874 after 1875, 2026-12-22). `.gitattributes` union does not help: GitHub ignores merge drivers (0065).

## Options
A. Keep one file, rebase by hand.
B. `wiki/queue/allowlist.d/N.txt`, one per card; the tool reads allowlist.txt plus all of them.
C. Move all lines to allowlist.d (conflicts with open PRs).

## Choice
B. Sorted read, same line format and rules. A symlink in allowlist.d is refused (fail closed); names not ending in `.txt` are ignored. Existing lines stay.

## Why
- Different files never conflict (0065).
- `/wiki/queue/` in CODEOWNERS already covers the directory, so the protection is unchanged; a test fails if a tool or config names allowlist.txt without allowlist.d.
- Rule 7 community check: not done (no Reddit access; not a practice question).
