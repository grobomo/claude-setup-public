# Lesson: do the side effect only after the step it depends on succeeded (#491)

The manager ran `secretary say ...; board qa-noted N` in a loop. `;` runs the second command whatever the first did. say was refused, qa-noted still ran: 4 cards were marked "noted" with no note posted. Fix: one command, `board qa-note N -F FILE`, that posts first and marks only on exit 0. Prefer one tool that owns both steps over two commands glued by `;` (or `&&` at least).

Check: make the first step fail (fake that exits 1) and assert the state did not change; then delete the rc check and see that test fail.
