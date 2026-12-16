# Lesson: an "unchanged, skip redraw" guard must test the thing it draws, not any similar element (#621)

The status-block guard asked "is there any `.cb` on the page?". The
alarm block is also a `.cb`, so the worker blocks could be gone and
the guard still said "drawn". Compare the guard with the exact set
of things the redraw produces (every block name), and make every
other renderer (the card list) re-check it.

Check: grep the guard; it must name the same keys the draw loop
writes (here `data-w`), not a shared class.
