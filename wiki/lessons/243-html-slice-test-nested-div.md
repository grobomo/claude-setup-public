# Lesson: a test that slices HTML with `${P%%</div>*}` breaks when you nest a new `<div>` in it (#243)

The footer test cut the chat footer at the first `</div>`, so adding a pictures `<div>` before the Ask button made it fail. Use a `<span>` (styled as flex) for inner pieces, or fix the test to match the real end. Check: after adding markup inside an existing container, run the whole suite, not only the new tests.
