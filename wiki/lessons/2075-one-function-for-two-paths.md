# Lesson: two code paths that do the same job need one shared function (#2075)
Topics: board-and-github testing

`say` moved a test card to Verify, `done` copied the older "Waiting on user" move, so the two drifted. Both now call `board_after_ask`. Test every path that posts an ask, and mutate each one back to the old code to see the test fail.
