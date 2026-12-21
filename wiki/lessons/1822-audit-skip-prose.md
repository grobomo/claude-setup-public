# Lesson: a grep-based audit must skip docs and comments or prose floods it (#1822)
Topics: testing

The first run listed 65 hits, mostly README and docstring text that quotes `board move`. Scan code files only, skip comment lines, and keep a real-tree test that asserts the known writer (`tools/board`) is found, so the skip rules cannot silently hide everything.
