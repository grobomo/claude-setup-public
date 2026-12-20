# Lesson: a tag on line 1 breaks line-anchored parsers (#1650)
Topics: router

The secretary prefixes line 1 of every post with a tag like "[L4 claude] ". The Saw: regex in tools/route-start was anchored at line start, so a Saw: written on line 1 never matched and #1638 stayed held (hold card #1647). Same family as the send-back marker on the last line.

- When a parser reads lines of text that tools post, allow the known tag prefix (one bracket group) on line 1, and test a tagged line.
- Keep the guard against mid-sentence matches: only the tag and a list marker may come before the word.
