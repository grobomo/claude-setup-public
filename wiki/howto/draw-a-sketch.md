# Draw a sketch, one shape at a time (#350)
<!-- Index: Draw a sketch, one shape at a time || tools/sketch-draw: add a shape, redraw all, look, repeat (#350) -->

For Claude: sketch an idea to show the user. Draw ONE shape, look at the whole picture, judge it, draw the next. `tools/sketch-draw` keeps the shapes as a list and redraws everything after each call, so every look is at the full sketch.

Loop (SK is a scratch folder you pick):

    tools/sketch-draw SK new 480 360
    tools/sketch-draw SK rect 20 20 140 60 blue
    tools/sketch-draw SK text 30 40 "WEB APP" blue
    tools/sketch-draw SK arrow 160 50 240 50

Each call prints the PNG path. Read that PNG, then decide the next shape (or `undo` the last one). Commands: new, line, arrow, rect, circle, text, undo, show, send. Colors: black red blue green yellow orange purple gray, or #rrggbb. `fill` after the color fills a rect or circle. Text is a 5x7 pixel font, upper case only. Output: SK/sketch.png (look at it) and SK/sketch.svg (vector copy).

Why this design: no image library or renderer exists on the server, so the tool has its own small rasterizer (stdlib only). A shape list instead of a canvas means undo is free and a bad call changes nothing.

Send it to the user (#618): when the picture is done, run `tools/sketch-draw SK send #N`. It commits SK/sketch.png to the private SKETCH_REPO under images/ (the same place and way as the comms-app sketch pad and pictures, so no new storage or token), then posts ONE comment on issue N with the image link through `secretary say`. SKETCH_REPO comes from the env or `~/.config/claude-setup/board.env` (OWNER/REPO). A missing or non-PNG file, a bad issue number or no SKETCH_REPO exits 2 with nothing uploaded and nothing posted. If the upload works but the post fails it exits 1 and names the uploaded file; run send again.

Tests: `bash tests/test_sketch_draw.sh` (reads pixels back from the PNG).
