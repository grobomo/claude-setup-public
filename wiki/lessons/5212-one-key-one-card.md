# Lesson: a dedupe key that means "built" must map to exactly one card (#5212)
Topics: workers

- A rule that drops a key once any card names it assumes one key, one card. Enforce that where the key is made (tools/delegate), not in the reader.
- Fixing the reader (wait for every part) needs parsing free text; refusing at the source is simpler.
