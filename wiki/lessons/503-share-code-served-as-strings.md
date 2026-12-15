# Lesson: sharing JS between pages that are Python strings

**Lesson:** pages here are JS inside Python strings, so a "shared kit" is one function on `window` in `help.js`, called at event time. `chat.js` and `app.js` load before `help.js`, so never call the kit at load, only from a click or paste handler.

**Lesson:** guard "only one copy" with a test that counts a distinctive call (`toDataURL("image/png")`) across all served scripts; a second copy raises the count and fails it. Proved by adding a copy: NP9 failed.

**Lesson:** keep the exact strings older tests match (NP7, NP8) when you move code; run the whole suite, not just the new check.
