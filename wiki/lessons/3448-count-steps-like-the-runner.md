# Lesson: a step number shown to the user must be counted by the runner's own rule, not by line position (#3448)
Topics: security testing

The ask names the gsu step that asks for the TOTP code. gsu numbers only the `$ gsu-KIND` lines its `run_steps` grep keeps, and skips `gsu-limit` (and `gsu-file` pins), so a plain line count or "card N's first step" gives a wrong number. `totp_lines` in tools/approval-queue copies the runner's kind list. The test proves it with the totp card second (step 4), because `plan` sorts cards by number: an order-dependent test fixture has to account for that sort.
