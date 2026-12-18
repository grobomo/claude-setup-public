# Plan: pictures in the todo app answer box (#120)
<!-- Index: Pictures in the todo app (#120) || shipped -->

Status: done 2026-12-10 (#120).

## Why
The user (#68) could not show me what a GitHub page looked
like: "would be good if I could paste pictures into the todo
app text box".

## Design
- Reuse the sketch path (#80): the PNG is committed to the
  private SKETCH_REPO; no new storage, token or boundary.
- Phone first: an "Add picture" button (file input,
  accept=image/*) opens the photo library, where screenshots
  are. Pasting an image into the box also works where the
  browser supports it (desktop; some phones).
- The phone redraws the image on a canvas (max 2000 px) as
  PNG; if over ~950 KB it uses JPEG 0.85 and shrinks until it
  fits SKETCH_MAX (1 MB). Redrawing also drops photo metadata
  (EXIF, e.g. location). The server accepts PNG or JPEG
  (magic bytes) for pictures; sketches stay PNG only.
- Server: new POST /api/picture {n, png, text}. It commits the
  PNG, then posts ONE comment on issue #n: the text plus an
  image link. So the picture is on the issue, where I read
  answers anyway.
- Shown in the thread as a thumbnail preview before sending.

## Tests
- Unit test with the fake gh: picture comment posted with the
  link; non-PNG -> 400; too big -> 413; bad issue -> 400.
- Screenshot job (real browser, CI): a 1600 px noise PNG is
  scaled to JPEG under 1 MB, previewed, sent to api/picture,
  and the preview clears.

## Not in scope
- Several pictures per answer (one is enough to start).
