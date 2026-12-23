# Lesson: to fit 38 columns, turn 4-space code blocks into fences first; it frees 4 columns and fixes blocks Markdown read as prose (#2397)
Topics: docs phone-ux

A 4-space indented block costs 4 of the 38 columns on every line. A fenced block (```) has no indent, so a 36-column command fits as is. A second gain: an indented block that follows a text line with no blank line between is not code in Markdown (it continues the paragraph), so the commands render as one run-on line. The fence makes it code again.

Then shorten what is still long with a variable line (`P=long-name.py`, then `python3 $P`), a `cd` into the module, or a glob loop. Move trailing comments like `(-> /var/log/journal)` into the sentence before the block: they are not part of the command and break a copy-paste.

Gotcha: a glob loop (`for t in tests/test_*.sh`) runs every matching file, which may be more than the list it replaces; check with `ls` first.
