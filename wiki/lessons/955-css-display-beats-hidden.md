# Lesson: a CSS display rule beats the hidden attribute, so add a [hidden] rule (#955)

The todo app's "Review gsu plan (0 steps)" buttons set `b.hidden=true` when the count was 0, but `#gsubtn{display:block}` overrides the browser's default `[hidden]{display:none}`, so they showed anyway. Fix: `#gsubtn[hidden]{display:none}`.

Check: grep the CSS for any id or class rule that sets `display` on an element the JS hides with `.hidden`. Mutate by deleting the `[hidden]` rule; the PW3 test fails.
