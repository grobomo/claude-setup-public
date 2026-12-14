# Lesson: once a canvas has a picture under the drawing, "erase" must remove ink, not paint white (#349)

The sketch pad's eraser was a white pen. That was correct while the background was plain white. Adding a picture under the drawing (#349) made the white pen wipe the photo too. The fix is two layers: strokes go on an offscreen "ink" canvas where the eraser draws with `globalCompositeOperation = "destination-out"` (which clears pixels, [MDN](https://developer.mozilla.org/en-US/docs/Web/API/CanvasRenderingContext2D/globalCompositeOperation)), and the visible canvas is white, then the pictures, then the ink layer on top.

A second trap: a photo saved as PNG is several MB (PNG is lossless, photos do not compress), so the existing 1 MB limit refused it. The app's other picture paths already fall back to JPEG; the sketch path now does too.

Check: draw on a picture, erase over it: the picture pixel comes back (browser test `sketch_picture` in take-screenshots.py).
