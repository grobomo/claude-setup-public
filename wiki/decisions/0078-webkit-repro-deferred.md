# 0078 Playwright WebKit for iPhone repro: deferred (#741)
<!-- Index: 0078: Playwright WebKit repro deferred (#741) -->

Status: accepted 2026-12-16 (manager, on merge of PR 520); was proposed 2026-12-16 (claude3, card #741; manager accepts on merge).

## Context
Card #741 (chat popup empty on iPhone) asks to reproduce in WebKit at iPhone size with before/after screenshots. Playwright (Python) is already vetted (0034), but its WebKit build is a separate browser download from Microsoft's CDN, not covered by 0034's pinned wheel hashes.

## Options
(a) Install WebKit now: a new unpinned binary download, plus system libraries; no sudo here, and the user is away. Rule 6 needs a review and a pinned hash first.
(b) Ship the reasoned fix, mark it unverified, and ask for a phone check (done in the PR).
(c) Vet WebKit as its own card (source, version, hash, container image), then reproduce.

## Choice
(b) now, (c) as a follow-up card if the phone check fails.

## Why
- Rule 6 forbids running an unvetted download, and the vetting needs the user's approval for a new binary source.
- The CSS change is small and cannot change Chromium layout (test HQ11b pins it).
- Honest status: the fix is a best guess from known WebKit flex-item iframe behaviour, not a reproduction.
