# Lesson: cap the one part that can grow, not the whole sticky header (#3843)
Topics: comms-app

A sticky header with max-height + overflow scrolls its own tail: a long title pushed the Summarize row out of view. Cap the title (h2) so the controls below always show. Check with elementFromPoint at the button center, not just "exists".
