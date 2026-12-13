# Plan: one style for every app page (#217)

Status: draft 2026-12-12. The user (receptionist chat 2026-12-11): consistent UI choices and styling on every page; align related icons; do not overcrowd buttons unless asked.

## What is true today (checked 2026-12-12)
- All 7 pages (todo, sketch, your time, browser live, activity, schedule, receptionist) are served by `modules/comms-app/serve-comms-app.py` and already share one stylesheet (`CSS`, served as `/app.css`, 226 rule blocks). JS also sets a few styles as strings.
- Drift is inside that sheet: 19 variables, but 44 distinct raw hex colors bypass them; 15 font-size values and 14 corner-radius values. (Recounted by the fresh review.)

## Design
1. Tokens in `:root` (and the dark-mode block): colors by role (fg, muted, line, accent, danger, ok, chip), a font-size scale (small, body, large, title), a radius scale (small, round), a spacing step. Names follow what each color does, not what it looks like.
2. Replace every raw value with a token. Values that only look different (like .3em vs .4em radius) merge into one step; changes stay small, so pages look the same or closer.
3. Lint test `test_app_css_tokens` (Python, in the existing test file): fails on a hex color outside the token blocks, and on a font-size or radius not in the scale. An allow-list holds deliberate exceptions, each with a reason.
4. Icons and buttons: screenshot every page at phone width (existing `take-screenshots.sh`); list misaligned icons and crowded rows; fix them; add principles to `wiki/ux-principles.md` ("Tokens only", "One icon row height", "Max N buttons per row unless asked"), each with a test.
5. Mutation check: put one raw hex back -> lint fails.

## Order (fresh review 2026-12-12)
1. Lint first, with an allow-list holding every raw value found today; each token step then shrinks the list.
2. Tokens include the dark-mode block and the style strings set from JS.
3. Screenshots of every page before and after; a pixel diff shows what changed.
4. Mutants: a raw hex, a font size outside the scale, a radius outside the scale.
5. Icon alignment is a separate ship after the tokens.

## Not chosen
- Stylelint (`color-no-hex`, used by Mozilla and Shopify): the usual tool, but it needs Node/npm (new dependency, rule 6) and our CSS lives in a Python string. The Python test does the same few checks.

## Research (rule 7)
- Docs/practice: Stylelint rules list (stylelint.io/user-guide/rules); Mozilla `use-design-tokens` (firefox-source-docs.mozilla.org, stylelint-plugin-mozilla); Shopify stylelint-polaris (polaris.shopify.com/tools/stylelint-polaris/rules). Common pattern: tokens plus a lint that bans raw values.
- Reddit (r/webdev, community opinion): searched; nothing on point (showcase posts only). No advice for or against.
