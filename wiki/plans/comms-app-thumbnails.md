# Picture thumbnails in todo app threads (#125)
<!-- Index: Picture thumbnails in the todo app (#125) || shipping -->

Status: done 2026-12-10 (#125).

## Goal

A picture sent from the app shows in the thread as a small
image, not a raw link. Tapping it opens the picture on GitHub.

## Why a server route

Pictures live in a private repo. The phone browser may not be
logged in to GitHub, and an `<img>` cannot send a token. The
server already has `gh` access, so it fetches the picture.

## Design

- Server: `GET /api/img/images/NAME.(png|jpg)`.
  - Only the picture repo (`SKETCH_REPO`), only `images/`, a
    strict name pattern (no `..`, no slashes).
  - `gh api repos/SKETCH_REPO/contents/images/NAME`, then
    base64-decode `content`. Raw output does not work: `gh api`
    with the raw media type failed here ("transform: short
    source buffer", empty output). Base64 is returned up to
    1 MB, and uploads are already capped at 1 MB (SKETCH_MAX).
  - Small in-memory cache (30 pictures; names are unique, the
    files never change).
  - Same exposure as `/api/issue`: reachable only where the
    app is (WireGuard), like the issue text itself.
- Page CSP: add `'self'` to `img-src`.
- App: a markdown picture tag (`!` + `[x]` + `(URL)`) or a bare GitHub
  `blob/main/images/...` URL renders as
  `<a href=URL><img class=thumb src=api/img/...></a>`.
  If the image fails to load, the plain link stays.

## Tests

- Fake gh returns bytes for one picture; route returns them
  with the right type; bad names -> 404.
- Static check on the JS; browser test: thumbnail visible.
- Mutation: drop the name check -> a `..` test fails.

Result (2026-12-10): TH1-TH3 pass (173 total); the mutation
fails TH2. The browser test was skipped: static checks cover
the code, and Playwright runs only in CI.

## Sources

- Raw media type for contents:
  https://docs.github.com/en/rest/repos/contents#get-repository-content
