# Lesson: for card ages without gh calls, read the board's saved cards copy (cards-v2.json), not board-snapshot.txt (#2815)
Topics: board-and-github shell-and-scripts

board-snapshot.txt has one line per card ("#N [Status] title {tags}") and no times. The cards copy that tools/board saves (gh-limit/cards-v2.json, BOARD_CARDS_CACHE) keeps each item's status, state, title, number, "updated" (project item, bumped by a Status move) and "iu" (issue updatedAt). Take the newer of the two as "last touched".

Check: `python3 -I -c 'import json;print(json.load(open(F))["items"][0])'` on the copy shows the keys.
