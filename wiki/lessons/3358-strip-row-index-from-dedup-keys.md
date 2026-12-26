# Lesson: a dedup key must not contain a row index (#3358)
Topics: comms-app testing

Selectors for repeated siblings (':nth-of-type(N)') made one problem look like many, so exact-key dedup filed a card per row. Strip the index from the key, keep the first finding, count the rest in its body.
