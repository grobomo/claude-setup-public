# Lesson: reuse an existing body-class hide pattern instead of adding new show/hide JS (#908)
The list page already hid the Scheduled tasks box for updates and recent modes with a body class and one CSS selector. Search needed only one more class toggled in filter() and one selector, so the x button and typing both work because both already call filter(). Look for the existing mode class before writing new visibility code.
Check: grep for `body.upd #` selectors before adding a visibility rule.
