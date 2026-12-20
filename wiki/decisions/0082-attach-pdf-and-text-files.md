# 0082: the app attaches PDF and text files, not only pictures (#774)
<!-- Index: 0082: the app attaches PDF and text files, not only pictures (#774) || proposed -->

Status: accepted 2026-12-16 (manager, on merge of PR 554); was proposed 2026-12-16 (claude5, card #774; manager accepts on merge). The rules below were decided by the manager on the card (#559).

## Context
The app takes pictures only (#120, #143, #243). The user wants to attach a PDF or a text file from the iPhone Files app, the Android picker and a desktop browser (part of #254, asked in #207). A file is the first thing the app stores that a browser could run: HTML or SVG served from the app's origin can run script there.

## Options
1. Any file type: runs script in the app's origin (HTML, SVG) or hides content Claude cannot read (archives, executables).
2. A short list of types, checked by extension only: a `.pdf` holding HTML passes.
3. A short list, checked by extension AND content, stored next to the pictures, served only as a download.

## Choice
Option 3.
- Types: PDF; text (`.txt .md .log .csv .json .yaml .yml .conf`). Extension must be on the list. PDF must start with `%PDF-`. Text must decode as UTF-8 and hold no NUL byte. No HTML, SVG, archives or executables. The server checks; the page only helps with a plain message.
- Size: 1 MB per file, like pictures. The GitHub contents API returns content only up to 1 MB, so Claude can fetch the file (`SKETCH_MAX`).
- Storage: `SKETCH_REPO`, folder `files/`, name made by the server (`file-TIME-RANDOM.EXT`; the user's file name is only a label, cut to `[A-Za-z0-9_. -]`, so it cannot break the link). Same pending/purge flow as `upload_picture` (#143): uploaded when attached, an x deletes it, unused ones are deleted after a day.
- Serving: only `GET /api/file/files/NAME`, always `Content-Disposition: attachment`, `X-Content-Type-Options: nosniff`, and a fixed type for the extension (text types go out as `text/plain`). The picture route never serves a file.
- Where: one picker (`accept` = `image/*` plus the types) in the new issue form, the comment box and chat. Issues and comments get a markdown line with the file label and its link; the app shows it as a download link. Chat passes the file inline to the receptionist like a picture.

## Limits
- The check is on the server for every path (upload, chat). A new type needs a line in `FILE_TYPES` and `FILE_NAME` and a test.
- A PDF can still hold active content; it is never opened inside the app, only downloaded.
- Files in the repo are linked with the repo's GitHub page; reading them needs access to that private repo, as for pictures.
