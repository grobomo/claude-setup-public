# Lesson: to stop a double answer, close the item locally, not via a GitHub post (#1327)
Topics: workers testing

When a second responder (the live desk) already answered, `secretary taken ID` marks the item done with no GitHub post, so `next` and `answers` skip it. **Lesson:** reuse the status column as the single "who owns it" switch; do not add a parallel skip list.
