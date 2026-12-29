# Lesson: a new comms-app POST endpoint must also join the path allowlist, or every call is a silent 404 (#3930)
Topics: comms-app testing

- What happened: the new `/api/chat/notes/ack` handler was written, but `do_POST` first refuses any path not in its allowlist tuple, so every test call got 404 before the token check.
- Rule: add the path to the allowlist in the same change, and test it over HTTP (token refused = 403 proves the request got past the allowlist).
- Also: the chat page JS is served as `/chat.js`, not inline in `/chat`; a test for page code must fetch that file.
