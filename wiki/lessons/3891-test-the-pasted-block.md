# Lesson: a how-to shell block is tested by extracting it from the page and running it in a temp HOME (#3891)
Topics: testing howto

The customer removes a key by pasting a block, so the test pulls that exact block out of the page and runs it with HOME and K set. A no-match run must leave the file byte for byte the same: only replace the file when a line matched. Hash the line with printf %s, not echo: the newline changes the hash.
