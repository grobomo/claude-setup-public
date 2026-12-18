# Lesson: read a shared rule from its one home, do not copy it (#1259)

The boundary-step regex (TOTP_TRIGGERS) lives only in claude-sudo-window.sh. approval-queue reads it from there at plan time, so a new trigger is picked up by both the plan builder and the grant-time check (#1241) with no second edit.

- Test the builder against the real checker (cut out `totp_unguarded`), not a copy of its logic.
- A guard line per card is simple; each code then approves one card's text.

Topics: shell-and-scripts testing
