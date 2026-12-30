# Lesson: a rule that retires work must leave a record someone reads (#4174)
Topics: workers testing

#3735 retired a delegate key after 2 claims and said so only on stderr. 77 keys went that way, 10 of them user priority, and nobody could say which were lost. A silent drop looks the same as done.

Check: when code gives up on an item (retire, skip, expire), ask where the row is that a person or an alarm reads, and write a test that fails when the row is missing. Never let a priority flag only sort the item: say what the flag means for the give-up rule.
