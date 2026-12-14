# Lesson: keep a shape list and redraw the whole picture each step (#350)

Drawing "one thing, then re-look at everything" is easiest when the state is data (a list of shapes), not pixels. Each call appends one shape and re-renders all of it, so undo is just a pop and a bad call can be rejected before anything is written. Render first, then write files (temp file + rename), so a crash never leaves a half sketch.

Gotcha: this server has no image renderer (no rsvg, PIL or cairo), so check `which` before designing around one. A tiny stdlib PNG writer (zlib + struct) is enough for lines, boxes, circles and a 5x7 pixel font.

Check: tests read pixels back out of the PNG, and a mutation that renders only the last shape makes the "whole sketch kept" test fail.
