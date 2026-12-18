# Lesson: when only one queued item can win the next round, refresh only that one (#1357)
Topics: workers testing

The merge sweep ran `gh pr update-branch` on every approved PR that was behind main, every tick (#1281). About 30 calls an hour, each starting about 4 workflow runs, flooded the free runner pool, and every PR waited 20-40 min. Only one PR could merge next anyway, and that merge made all the others behind again, so their fresh CI was thrown away.

- Spend a costly shared resource (CI runners) on the item that will actually be served next, the oldest; the rest wait for a slot.
- Free a slot on every way the holder's turn can end (merged, closed, CI finished, head replaced) plus a timeout, or one stuck holder blocks the queue.
- Test fakes can pass gates the real system would refuse (here every PR's checks read green). Make the test case unambiguous (the red holder is also sent back) rather than trusting one field.

Check: `grep -c "since its CI ran" claude-work.log` per hour is close to the number of merges that hour.
