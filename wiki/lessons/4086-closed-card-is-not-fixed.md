# Lesson: a monitor that alarms on level changes must also look at whether its card is still open (#4086)
Topics: general

State alone ("already alarmed") goes stale when a person closes the card without fixing the cause. Keep the card number in the state and ask the board whether it is open. Treat a failed check as "unknown": post nothing, so an outage cannot create duplicates.
