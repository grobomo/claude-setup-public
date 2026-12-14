# Lesson: flags after a positional argument

A CLI that only parses flags before its positional args turns later flags into text. For a tool that posts text, that means garbage goes public.

- **Lesson:** parse known flags at both ends, and also refuse text that is only a file path. Refusing was the #406 stopgap; accepting is what people type.
- **Gotcha:** the refusal test in #406 passed for the wrong reason (the -F file did not exist). Use a real file in tests.
