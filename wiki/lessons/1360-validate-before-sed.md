# Lesson: validate template values with a strict regex before sed, so the fill step needs no escaping (#1360)

When a script fills `__PLACEHOLDER__` slots with sed, a value with `|`, `&`, `"` or a newline breaks the sed command or the JSON. Escaping each context is easy to get wrong. Instead, refuse any value that does not match a tight pattern (12 digits, an ARN of the same account, CN from `[A-Za-z0-9._-]`); then the plain substitution is safe. The test feeds a quote in the CN and checks the refusal.

Topics: shell-and-scripts security
