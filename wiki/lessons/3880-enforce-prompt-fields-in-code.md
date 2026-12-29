# Lesson: a field the prompt asks for is not there until code checks for it and asks once more (#3880)
Topics: comms-app testing
<!-- Index: Lesson: enforce prompt fields in code (#3880) -->

The receptionist prompt asked for Title:, Details: and Priority: lines on every new request, but nothing checked, so requests reached the secretary without them (#3880, part of #1728).

- Check the field in the server after the turn (a regex on the answer), not only in the prompt.
- On a miss, ask once more in the same session (`--resume SID`) so the model keeps the chat context; never loop.
- If it still misses, do not drop the request: queue it anyway and log one line, so a lost request never hides a format problem.
- Slot a new prompt into a command by its known position (after `CLAUDE_BIN -p`), not by `index("-p")`: a wrapper such as `systemd-run -p` can hold the same flag earlier.
- Test it with a fake claude whose answer depends on a mode file, and count the calls it gets.
