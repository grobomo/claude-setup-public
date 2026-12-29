# Lesson: a shared HTML snippet joined into str.format() templates must contain no braces, so assert it (#3913)
Topics: comms-app

The comms-app pages are `str.format()` templates. The shared header
(modules/comms-app/page_header.py) is concatenated into them at import
time, so one `{` or `}` in it (a CSS rule, an inline style) would break
every page with a KeyError at request time, not at import. The function
asserts its output has no braces; CSS lives in a separate constant that
is appended to app.css instead. A guard test with an explicit WAITING
list (pages not moved yet, with their exact count) lets a migration land
in parts without the guard going soft.
