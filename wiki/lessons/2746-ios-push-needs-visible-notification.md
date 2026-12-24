# Lesson: on iOS every push must show a notification or the subscription is revoked (#2746)
Topics: workers

Apple and WebKit allow no silent web push. A push handler that does not call showNotification (for example a data-only push to set the badge) revokes the subscription, and the user must allow notifications again. Apple's developer pages render with JavaScript, so a plain fetch returned only the title; adding `.md` to the documentation URL returned the full text.

Check: grep the service worker for a `showNotification` call on every code path of the `push` handler.
