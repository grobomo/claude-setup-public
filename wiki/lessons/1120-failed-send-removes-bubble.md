# Lesson: when a failed send puts the text back for a retry, also take back the "you" bubble, or every retry adds a duplicate (#1120)

- What happened: the receptionist chat drew the user's bubble before the request; on 413/400/500 it put the text and pictures back in the box, but the bubble stayed. Three failed sends and one good one showed four identical questions.
- Rule: optimistic UI (draw first, send after) needs an undo on every failure path, including the network `.catch`.
- Check: a screenshot test that fails, retries and then succeeds, and counts the bubbles (take-screenshots.py, `chat_pictures`).
