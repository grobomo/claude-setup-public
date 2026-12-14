# Lesson: shrink the drawing, not the tap area (#377)

The user wanted the row Stop button smaller so it stops crowding the status text, but ux-principles.md requires 44 px tap targets. Both hold if the button stays 44 px and only its drawing (a ::before box) shrinks to 1.7em; small negative margins give back the layout space the invisible part takes. The pause symbol is two CSS gradient bars, so the markup stays ASCII.

Gotcha: `git checkout -- .` to undo a test mutation also threw away the real uncommitted edits. Commit first, then mutate, then `git checkout`.

Check: the SO5 test pins the CSS; the browser test checks the button box is >= 44 px while the ::before has a background.

Source: the 44 px tap-target rule in [ux-principles.md](../ux-principles.md) (Phone first), which cites [Apple HIG](https://developer.apple.com/design/tips); cards #330 and #377.
