# Plan: one style for every app page (#217)
<!-- Index: UI tokens: one style for all pages (#217) || proposed -->

Status: done 2026-12-13 (#217): tokens, lint, screenshot pass, icon alignment and the UX principles are on main (steps 2 and 3 below).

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

## As built: step 2 (2026-12-13)
- 32 tokens added to the `body{}` block. Dark mode needs no overrides yet: every new token was the same in both modes before.
- Colors by role: `--on-accent`, `--paper` (drawing pad stays white), `--accent`, `--bubble`, `--link`, `--gray`, `--danger`, `--danger-fg`, `--ok`, `--ok-bg`, `--ok-fg`, `--chosen`, shadows and scrims.
- Font scale: `--fs-xs` .75, `--fs-s` .85, `--fs-m` .9, `--fs-l` 1.1, `--fs-xl` 1.2, `--fs-2xl` 1.6, `--fs-title` 1.8em, `--fs-input` max(16px,1em).
- Radius scale: `--r-s` .4em, `--r-m` .6em, `--r-l` .8em, `--r-pill` 1.2em.
- Merged (small visual changes, check in the step 3 diff): .7->.75em, .8->.85em, 14px->.85em, 1.05->1.1em, 1.5->1.6em fonts; 4px/6px/.3em->.4em, .5em/8px->.6em, .75em/12px->.8em, 1.1/1.3em->1.2em radii; #888->#6b6b6b gray, #c33->#d33 danger, #a11->`--stop`, #8884 list border->`--line`; search box 16px->max(16px,1em).
- Bug found: `var(--mute,#999)` named a token that never existed, so it always used #999. Now `var(--muted)`.
- Allow-list is empty: the lint allows no raw values. App JS sets only user-chosen values (text size, pen color), so it needed no tokens.
- Mutants: raw `#888` back -> TK1 and SR5 fail; `--fs-2xl` set to 1em -> HQ8 fails (it now resolves tokens).

Fix (2026-12-13): `#chattab span` .7em -> .75em wrapped the header in CI screenshots (1b64bf9). Added `--fs-2xs:.7em` for it; the header row has almost no spare width.

## As built: step 3 (2026-12-13)
- Screenshot pass over the latest CI set (all pages, 390 px, light and dark). No local browser here, so the browser checks run in CI.
- Fixed: chat button floated mid-row on sub-pages -> sits beside "?" like on the list (list stays centered, #162). Settings: the two links ran together on one line -> one 44 px row each; "Follow phone text size" was a small unstyled button -> joins the outline-button rule.
- No crowded button row found beyond the reaction row, which the user asked for (#94 #121).
- Regression found in the after-screenshots and fixed: on the Receptionist page "+" slid under "?" (an id rule removed its room). The browser check now measures the last title icon on every page.
- New principles: Tokens only, An icon keeps its spot on every page, No crowding unless asked. Tests: UI1, UI2, `chat_by_help` and the Settings check in take-screenshots.py.
