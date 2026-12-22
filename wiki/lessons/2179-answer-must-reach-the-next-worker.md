# Lesson: an answer that is not in the next worker's brief is not an answer (#2179)
Topics: workers board-and-github

Card 2160 was flagged by three workers: answer-flag relabelled the card, the next worker started from the card body and Plan only, and flagged the same "can't do" before it ever saw the manager's reply. Three fixes, one per gap: a way to close a met card (`--done`, no relabel), the answer in the brief, and a stop after two same flags with no answer.

Gotcha: the claim gate refuses any "done" text without an "Evidence:" line, so a `--done` reason carries one.

Check: tests/test_route_repeat_flag.sh, tests/test_route_start_answer.sh, tests/test_answer_flag.sh.
