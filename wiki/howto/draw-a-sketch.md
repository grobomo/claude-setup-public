# Draw a sketch, one shape at a time (#350)

For Claude: sketch an idea to show the user. Draw ONE shape, look at the whole picture, judge it, draw the next. `tools/sketch-draw` keeps the shapes as a list and redraws everything after each call, so every look is at the full sketch.

Loop (SK is a scratch folder you pick):

    tools/sketch-draw SK new 480 360
    tools/sketch-draw SK rect 20 20 140 60 blue
    tools/sketch-draw SK text 30 40 "WEB APP" blue
    tools/sketch-draw SK arrow 160 50 240 50

Each call prints the PNG path. Read that PNG, then decide the next shape (or `undo` the last one). Commands: new, line, arrow, rect, circle, text, undo, show. Colors: black red blue green yellow orange purple gray, or #rrggbb. `fill` after the color fills a rect or circle. Text is a 5x7 pixel font, upper case only. Output: SK/sketch.png (look at it) and SK/sketch.svg (vector copy).

Why this design: no image library or renderer exists on the server, so the tool has its own small rasterizer (stdlib only). A shape list instead of a canvas means undo is free and a bad call changes nothing.

Not built yet (next PR): sending the finished PNG to the user. Plan: reuse the comms-app picture path (commit to SKETCH_REPO images/, link on the card, see wiki/plans/comms-app-pictures.md), so no new storage or token.

Tests: `bash tests/test_sketch_draw.sh` (reads pixels back from the PNG).
