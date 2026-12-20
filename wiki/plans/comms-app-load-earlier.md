# Plan: load earlier messages (#124)
<!-- Index: Load earlier messages in the todo app (#124) || shipped -->

Status: done 2026-12-10 (#124).

## Now
A thread shows only its last 5 messages
(`items[-5:]` in serve-comms-app.py), and only the
first 100 comments are fetched. Older ones cannot
be reached in the app.

## User feedback (2026-12-10)
First idea was "pull down at the top to load".
The user: pulling down closes the thread (#91).
Wanted: load more on reaching the top, no pull.

## Build
1. Server: `api/issue/N?show=K` returns the last K
   messages (default 5, 5..500). All comment pages
   are fetched (per_page=100, page loop), and the
   reply says how many there are (`total`).
2. App: when the thread is scrolled to the top and
   earlier messages exist, 10 more load at once.
   The message you were reading stays in place
   (distance from the bottom is kept).
   A "Load earlier (N more)" line at the top does
   the same on tap (short threads cannot scroll).
3. Pull-to-close (#91) is unchanged. It only starts
   at the very top, and a load moves the view down,
   so it closes only once everything is shown.
4. Reactions, sends and edits reload with the same
   K, so loaded history stays open. A new thread
   starts at 5 again.

## Tests
- static: show=K clamps, total, load line text.
- browser (CI): open #2 (11 messages); scroll to
  top -> 15 or all shown, a reading message stays
  in place; the line disappears when all shown.
- mutation: drop the keep-place step -> test fails.
