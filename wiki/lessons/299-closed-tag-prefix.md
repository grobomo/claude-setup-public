# Lesson: when a list of tags is copied into several readers, extend every copy and match the closing bracket (#299)

Adding worker tags `[L3 claude2]` .. `[L3 claude9]` meant three edits, not one: tools/secretary (writer and its own reader), tools/board and the comms-app `is_claude` each keep their own copy of the speaker list. The #276 comment next to SPEAKERS named the other two copies; without it, the board would have shown worker comments as user news.

Second point: readers use `startswith`, so each tag keeps its closing `]`. `[L3 claude1]` is then not a prefix of `[L3 claude10]`, and a made-up `[L3 claude10]` stays a user comment.

Check: `grep -rn '\[router\]'` (any existing tag) finds every copy; a test per reader feeds one in-range tag and one out-of-range tag (claude1, claude10).
