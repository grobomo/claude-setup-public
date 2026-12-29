# 0277: a feedback memory must name its enforcer, checked by a hook
<!-- Index: 0277 memory names its enforcer || PreToolUse hook on memory writes (#4004) -->
Topics: workers testing

Status: proposed (#4004, part of #1728)

## Context
The user (2026-12-28, chat item 8454): "Can you enforce principles like that with hooks? Make that a principle too lol". Global rule 3 now says each principle gets an automatic check where possible and the memory file names it ("Enforced by: PATH" or the dl- key). Nothing checked that rule, so it was itself only a memory note.

## Options
1. A test in run-local-tests that scans memory files. Memory lives outside the repo, in each user's HOME; CI never sees it.
2. A PreToolUse hook on Write|Edit of memory files. Checks at the moment a memory is written, on every session that installs the continuous-work hooks.
3. A Stop hook that scans all memory. Slower, and it reports after the fact.

## Choice
Option 2, plus `tools/list-unenforced-memories` for a one-time backfill of old files.

## Why
- Only the write path sees every new feedback memory; hooks give deterministic control (code.claude.com/docs/en/hooks-guide), the point of the principle itself.
- Accepted values: a repo path, a dl- key, or `none: WHY` with 3+ words, so a principle with no machine check can still be saved, but must say why.
- An Edit is checked on the text after the edit, so removing the line is denied too.
- Fails open on any parse or read error and does no network or subprocess work (lesson 602: a slow PreToolUse hook fails open anyway).
- Only `type: feedback` is checked; user, project and reference memories are facts, not principles.
