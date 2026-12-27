# Lesson: board add puts a planner draft's step key at the start of the title (#3472)
Topics: workers board-and-github

`tools/board add` reads the body line `Why: planner draft KEY`. If the title does not already start with KEY, the card is created as `KEY: TITLE`, so a step can be found by its key. The rule runs before the twin check, so the check sees the final title.

Check: `bash tests/test_board_plan_key_title.sh`.
