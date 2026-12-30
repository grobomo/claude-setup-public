# Lesson: a word ban on prose must strip quoted evidence first, and match whole words with hyphen guards so keys like pin-of-N pass (#4275)
Topics: testing board-and-github

A reply often quotes the user or a log ('> pinned to 1199', `pin`). Banning the word everywhere would refuse honest quotes. tools/secretary `no_pin_word` drops fenced blocks, '>' lines, backtick spans and double-quoted spans, then matches `(?<![\w-])(pin|pinned|unpin)(?![\w-])`. Plain `\b` would match pin in pin-of-3, because '-' is a word boundary. Test: tests/test_secretary_say_refuses_pin.sh (dl-308ff39a, #1728).
