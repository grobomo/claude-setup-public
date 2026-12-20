# 0025: user screenshots were never opened by anyone
<!-- Index: RCA 0025: user screenshots were never opened by anyone -->

Found: 2026-12-15, while reading #621 (the user had posted
screenshots and the answer said they "could not be read").
Card: #627. Fix: this change.

## Symptom
58 screenshots posted since 12-10. Transcripts (complete
since 12-05) show 2 ever opened, both by hand in #621. The
user drew the picture to explain a problem and got a reply
that ignored it.

## Cause chain (5 whys)
1. Why unread? Every reader got only the markdown link.
   The images live in a private repo; a link needs gh auth.
2. Why only the link? `secretary next` printed the item body
   as is. L2 runs with `--tools ""` (no files) so it could
   only guess from the link text, and wrote "screenshots
   could not be read". Workers got the card text, no files.
3. Why did nobody add a download? The comms app (#125, #505)
   was built to upload and show pictures to the user.
   Nobody owned the other direction: a reader opening them.
4. Why no alarm? "Reply posted" looked like "item handled".
   Nothing tied a screenshot to a proof that it was seen.
5. Why did tests pass? They tested upload and display, not
   that a reader could open the file.

## Fix
- `tools/card_images.py`: finds image links (only the
  card owner's repos) and downloads them with
  `gh api ... -H "Accept: application/vnd.github.raw"`.
- `secretary next`: downloads to STATE/images, prints
  "IMAGES (open each with Read ...): PATH".
- `secretary done`: refused unless the reply has one
  "Saw: what it shows" line per image, or
  `--no-images-needed WHY`.
- L2 triage and dispatch: images go into the model's empty
  cwd, tools are exactly `Read`; a failed download is named
  ("image download failed: NAME").
- `route-start`: lists each image (name plus a fetch
  command) after the card text. Nothing is copied to a
  shared folder (a /tmp copy would let other accounts read
  the user's pictures); each worker fetches into its own
  `mktemp -d` folder.
- Tests: tests/test_card_images.sh and the L2 test file.

## Not covered (known)
- Live check that Sonnet in `--restricted` mode really opens
  a file with `--tools Read --allowedTools Read`: the tests
  use a fake claude. Watch the first L2 log line with an image.
- Every worker, local or remote, uses the fetch command.
