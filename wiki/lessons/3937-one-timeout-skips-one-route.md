# Lesson: wrap a per-item call in its own try, so one slow item skips itself (#3937)
Topics: router
A timeout raised inside a loop over routes was caught by the outer step, which ended the whole check pass. Catch it at the call, log one line naming the item, and `continue`.
