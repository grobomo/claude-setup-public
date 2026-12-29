# Lesson: a tag that says "no card fits" must be checked by the posting tool, not remembered (#4148)
Topics: board-and-github workers

A chat tagged `new` was answered on an unrelated card (RCA wiki/rca/0064-chat-reply-on-wrong-card.md). The tag was there; the tool that posts never saw it. Pattern: give the posting command the id of the thing it answers (`secretary say #N --item ID`), and refuse when the source data contradicts the target. Count only the user's own words as proof (#N typed by the user), not the assistant's reply, which may itself be the mistake.
