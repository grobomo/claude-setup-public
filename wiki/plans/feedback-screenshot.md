# Plan: feedback picture (#143)
<!-- Index: Feedback picture (#143) || building -->

Card: claude-comms#143. Phase 1 only.

Status: done 2026-12-14 (phase 1 built, #143; phase 2 page capture parked, own card).

## Why
The user wants to show what they saw
when they file feedback from the "?"
menu (#142).

## Design (phase 1)
- Reuse the #120 picture path: same
  "Add picture" button (file input,
  accept=image/*), same canvas shrink
  (PNG, else JPEG under 1 MB, EXIF
  dropped), same commit to the private
  SKETCH_REPO. No new storage, token
  or security boundary.
- Form shows a thumbnail; tap = big
  view; x removes it.
- Server: /api/new takes optional
  "pngs" (1 to 5). It checks all, then
  commits them (#120 code) BEFORE the
  issue, and adds the image links to
  the issue body. Bad picture -> 400,
  no issue made (user retries).
- Why the body, not a comment: #149
  calls a Queued card "new" while it
  has no comments; a picture comment
  would hide new feedback.
- Inline display already works: #120
  pictures show on the user's phone.

## Tests
- Fake gh: body has the image link;
  bad bytes -> 400 and no issue;
  no picture -> body unchanged;
  0 comments after create (mutation:
  post as a comment -> test fails).
- Screenshot job: pick a picture in
  the feedback form, thumbnail shows,
  submit clears it.

## Phase 2 (later, own card)
Capture the current page as an image
(a library such as html2canvas). Needs
a rule 6 vet first.
