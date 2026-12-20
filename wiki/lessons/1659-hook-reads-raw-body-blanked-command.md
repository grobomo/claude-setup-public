# Lesson: a command guard finds the command in blanked text but reads its arguments from the raw text (#1659)
Topics: hooks

Quoted strings and heredocs are blanked (block-sudo-probes.py shell_text) so text that only mentions `gh pr review` is data. But the review body itself is usually quoted or a heredoc, so it is blanked too: match the command on the blanked text, then search the raw command (and any -F file) for the body phrase. Test both: a mention in a heredoc must allow, a body in a heredoc must deny.
