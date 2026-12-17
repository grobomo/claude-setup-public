# Lesson: one CSS rule hides a floating button under every dialog, not a z-index per dialog (#972)

The "?" (z-index 11) sat over the New issue and Settings x. A z-index race with each dialog is fragile (ties are won by DOM order, #142 relied on that). One `body:has(dialog open) #help{display:none}` rule fixes all form dialogs. A test that clicks the button while the dialog is open (an old #142 line did) must be changed to assert it is gone.

Check: tests/test_help_hidden_in_dialog.py; browser check was skipped here (#694).
