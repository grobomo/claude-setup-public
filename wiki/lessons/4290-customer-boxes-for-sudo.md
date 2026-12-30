# Lesson: a guide for Claude must hand every password-sudo step to the customer as a marked box (#4290)
Topics: testing

When the customer keeps the sudo password, Claude stops at the first `sudo` (#1199 practice run). Mark each such box, make it set its own variables, and have playbooks use `--ask-become-pass` and tee a log Claude can read. Test it by box, not by line: a continuation line (more indent) must stay part of its box.
