# Lesson: a mutation test must remove the rule alone, not the rule plus its fallback (#480)

I removed "why" from the question-word list and the tests still passed: the sample title ended in "?", and that second rule also said yes. A mutation is only caught if some test depends on that rule alone. Fix: one sample title per rule, without the other rule's signal ("Why did the card go back to Next", no "?").

Check: mutate each rule on its own and see a FAIL. If none appears, add the sample that isolates it.
