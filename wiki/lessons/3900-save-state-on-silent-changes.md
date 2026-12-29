# Lesson: when you stop announcing a change, still save the state it moved, or the next poll sees it again as new (#3900)
Topics: comms-app testing

The chat relay `updates()` saved its watch file only when it had a line to send. While every change produced a line, that was fine. After #3900 stopped relaying "working on" and card moves, those changes were silent, so nothing was saved; the next poll treated a watched case as a first look again and skipped a real reply (test U6 failed).

Rule: save on "state changed", not on "something to say". Compare a dump of the state before and after (`json.dumps(e, sort_keys=True)`).
