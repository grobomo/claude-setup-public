# Lesson: a tool that posts a note on a card must repeat the open ask marker, or secretary refuses it (#1193)

`secretary say` refuses a comment without an ask marker while the card has an open question, because the comment would hide the app's buttons (#177). Any automatic poster (deploy notes, live checks) should first run `secretary open-ask OWNER/NAME#N` (#850) and append the printed marker as the last line. Also decide whether a refused note is a real failure: for a passing check it is not, so log it and go on; otherwise the deploy warns about a check that passed (#1139).
