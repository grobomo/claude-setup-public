# Lesson: gate a repeat job on "new input", not on the age of its last output (#3555)
Topics: workers

An age skip hides starvation: the board starved, the last post was 30 s old, no draft started. Hash the inputs (feed + main head) into the tick row; skip only when the newest draft was empty and the hash is the same. **Lesson:** a skip row must not carry the hash, or it hides the empty row it depends on.
