# Lesson: print the one-card-per-task hint where the task arrives, not only where it is refused (#4667)
Topics: secretary

The refusal in tools/doing came too late: the task already ran under the chat card (#4156, #4164). Print the hint in `secretary next` for a chat item. Gotcha: in a test, use a separate DB per case, since `done` may not close a chat item.
