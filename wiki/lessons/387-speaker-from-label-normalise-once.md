# Lesson: when a new signal means "Claude said this", turn it into the existing signal once, at the edge, instead of teaching every rule about it (#387)

The comms app decides "who spoke" from a `[claude]` tag at the start of the text (`is_claude`). Cards made by `tools/board add` carry the label `by-claude` but no tag, so their body showed as the user's bubble and its `<!-- ask: -->` marker gave no buttons. Two places read the speaker: the bubble side (`who`) and the button rules (`ask_rules.pick`, which only sees text). Fix: in `issue()` the label sets `who`, and the copy of the bodies handed to the rules gets a `[claude] ` tag. The rule table and its other users (secretary, the list) stay untouched; the shown text is not changed.

Second gotcha: a test expecting "yes" and "no" buttons would fail in the browser. By design (#69, test A1) an answer that reads as "no" is never a button; the user types it in the comment box. Read the drawing code before writing the expected buttons.

Check: a fixture with only the label (no tag) must give `who=claude` and the ask options; remove either half of the fix and the test must fail.
