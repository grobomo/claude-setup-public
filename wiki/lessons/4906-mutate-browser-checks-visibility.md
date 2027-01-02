# Lesson: a browser check on hidden DOM passes a mutation; assert visibility (#4906)
Topics: testing

Playwright `all_inner_texts()` still returns the text of a `hidden` element (innerText falls back to textContent when not rendered). My first mutation (history list always hidden) passed. Add `page.is_visible(SEL)` next to any text check, then mutate to prove it fails.

Also: `tools/check-comms-app-browser --run SCRIPT DIR` runs one test in the browser container in about a minute, instead of the whole screenshot script that was killed at 500 s.
