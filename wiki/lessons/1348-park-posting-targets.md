# Lesson: a posting-target issue must be parked on create, or it counts as work (#1348)

A bot-made issue that only receives comments sits in Queued and is handed out as work. Park it once and record that in the state file, so a re-run does not move it again, and a failed move is retried without blocking the post.
Topics: board-and-github shell-and-scripts
