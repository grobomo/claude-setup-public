# 0008: a // comment cut chat.js short
<!-- Index: RCA 0008: a // comment cut chat.js short -->

Found: 2026-12-11 CST, by me, while reading
the code for #152; CI (take-screenshots)
also failed on the ship that carried it.

## Symptom
The #144 ship (public 345fb57) served a
chat.js that does not parse: the chat page
loads but shows nothing. The live app was
not restarted, so the phone never got it.

## Cause chain (5 whys)
1. Why no parse? In add(), a mid-line
   `// #144: below` comment hid the rest of
   the line: the append call and the `}`
   that closes add().
2. Why mid-line? The embedded JS is written
   as long lines; my patch put the tag
   comment where a newline was missing.
3. Why did local tests pass? They match
   strings with curl; no test parses JS,
   and this server has no JS engine.
4. Why not caught before the push? Only CI
   runs a browser (Playwright). It did catch
   it, but after the push.

## Fix
- Newline after the comment (add() whole).
- CJ1: the append starts its own line.
- CJ2: no served JS line (app, help, chat,
  top) has `// ...` followed by code ending
  in `;` or `}`.

## Prevention
- Done: CJ1, CJ2 in test_serve_comms_app.sh;
  mutants (this bug; same bug in app.js)
  both killed.
- Done: lesson "a // comment eats the rest
  of the line".
- CI stays the gate: no app restart before
  green CI (it held this time).
