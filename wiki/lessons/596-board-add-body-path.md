# Lesson: a card body that is only a path is a mistake (#596)

Card #590 was made with `board add Queued TITLE /tmp/.../card.md`. The issue body became the path text, and the worker (another Unix user) could not read the file. A tool that takes free text cannot tell a path from prose, so it must refuse the obvious mistake and offer a safe way: `board add ... -F FILE` reads the file content into the body (same as `secretary say -F`).

Rule: one token starting with / or ~ with no spaces is refused; a sentence that mentions a path is fine.

Check: `bash tests/test_board.sh` (AF1-AF6); mutating the `-F` parse or the path check fails them.
