# Plan: "?" help button (#142)

The user wants a floating "?" at the
top right of every app page with two
choices: open chat, submit feedback.
Screenshots are a separate card
(#143).

## Design
- One shared script, `help.js`, like
  `top.js` (#95). Loaded by the list,
  chat, sketch and stats pages.
- "?" opens a small menu:
  "Open chat" | "Submit feedback".
- Chat: a panel holding the chat page
  in an iframe (`chat?embed=1`: no
  title, no back link). Buttons:
  minimize (panel hides, a small
  "chat" tab shows next to "?") and
  x (hides both). The iframe stays,
  so the text stays; after a reload
  the chat page reloads its history
  (sid in localStorage).
  CSP: host pages get
  `frame-src 'self'`; every reply
  gets `frame-ancestors 'self'`
  (header only: browsers ignore it
  in a meta tag).
- Feedback: the new-issue form moves
  from app.js into help.js, so every
  page has the same form. Two modes:
  - "+" on the list: stays open after
    create (today's behavior).
  - "?": closes on success, then a
    "Sent" popup for 1 s; on failure
    stays open with the error.
- On the chat page, "Open chat" is
  hidden (already there).

## Not in this step
- Wiki pages: rendered by another
  service as static files; add later
  if wanted.

## Tests
- Server test: help.js served as JS;
  each page loads it; CSP headers.
- Screenshot run (CI, Playwright):
  ? menu, chat open/minimize/close
  keeps text, feedback from ? closes
  + "Sent", "+" stays open, failure
  stays open. Mutation: break the
  close-on-success branch.
