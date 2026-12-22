# Lesson: a "nothing to do" ending needs evidence a machine can check, or the card waits for a human forever (#2017)
Topics: board-and-github routing
<!-- Index: Lesson: a DONE ALREADY ending needs checkable evidence (#2017) -->

Source: #2017, #333, #1728.

Seventeen P0 cards sat in Queued with the manager label because a worker ended with "DONE ALREADY:" and the router (#333) only noted it and left the card put. Nothing ever moved it, so the pipeline needed a person to read and close each one (#1395).

The fix: the router runs `tools/claim-gate` on the worker's raw last message (not the cleaned text: `clean()` strips links). Pass: note, release, `route-act verify` (Verify, QA closes it later, #167). Refused or gate not runnable: the old path (manager label plus note) with the refusal line added, so the manager sees why.

The worker prompt (`tools/route-start`) now asks for an `Evidence:` list in the claim-gate format, otherwise the gate always refuses.

Check: a fake gate that passes gives one `verify`; one that refuses gives `unlabel` and no `verify`; a plain FLAG never calls the gate. Mutation: make the gate always pass and the refuse test fails.
