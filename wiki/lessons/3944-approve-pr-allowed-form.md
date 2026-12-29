# Lesson: approve-pr accepts only a reason that starts with evidence, is not blank, and does not outrun an auto-review of "changes" (#3944)
Topics: board-and-github workers
<!-- Index: Lesson: the allowed form of an approve-pr call (#3944) -->

`tools/approve-pr N [--head HEX] REASON` is refused unless the call has this form, each point read from the tool's docstring and code:
- REASON is not empty or all blank (exit 4, #3884): an unset shell variable must not skip the gate.
- REASON keeps its line breaks and an "Evidence:" list starts its own line (#1751); the claim gate runs before the .ok file is written, so a refused review leaves nothing behind (exit 2).
- REASON must not start with "Manager: OK on ..."; the tool writes that header itself (see [approve-pr writes its own header](1728-approve-pr-writes-its-own-header.md)).
- The PR must be open and its title must carry a card number; otherwise exit 1 or 2.
- If the saved auto-review of this head says "changes", exit 5; only `--over-changes "reason"` approves, and the trail then reads "over auto-review changes".
- `--head HEX` (7-40 hex, right after N, #3981): if the PR head does not start with HEX, exit 7 "head moved: reviewed X, now Y", nothing written or posted. The deny hook allows `approve-pr N --head HEX REASON` and nothing more.

A push changes the head, so the .ok file no longer matches: approve again.

Source: `tools/approve-pr` docstring and lines 205-245. The 2026-12-28 manager story behind the card was not readable by this worker.

Check: `tools/approve-pr N "$(printf 'Reason.\nEvidence: OWNER/REPO#N')"` prints "approved" or a refusal with an exit code from the list above, and nothing is written on a refusal.
