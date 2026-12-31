# Lesson: size a batch from the demand passed in, not from a fixed default (#4523)
Topics: workers

A split run was asked for k 7-9 cards but a fixed env default capped its step keys at 3, and a 900 s back-off ran even when keys were free; 34 keys sat idle. Take the batch size from the caller's number (already capped upstream) and keep env as a lower cap only. Put the supply (free keys) next to the idle-worker count in the alarm line, so the mismatch shows at once.
