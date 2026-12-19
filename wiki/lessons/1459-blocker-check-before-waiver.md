# Lesson: in a gate with waivers, test "is it a blocker" before "is it waived", or one config line silently disables the gate (#1459)
Topics: security

The release audit read waivers first, so a line `secrets: x` turned a leaked key into "waived" and exit 0, against plan 0115. Order the checks so the hard rule runs first, and keep a test that seeds a blocker plus a waiver and expects exit 1.
