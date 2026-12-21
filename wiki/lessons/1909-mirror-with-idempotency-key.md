# Lesson: when you mirror a store into a hub, keep the local store as the source and send with an idempotency key (#1909)
Topics: testing

Tools/deadline keeps the phone-alert path on the local store and only mirrors into the hub. A hub outage then costs a warning line, not an alert. The Idempotency-Key ("deadline-ID-WHEN") makes a retry, or a crash between send and save of the hub id, give no second hub row; the test deletes the saved hub ids and re-imports to prove it. Gotcha: the word `done` as a shell argument trips shellcheck SC1010; call it through a quoted function arg.
