# Lesson: a judge exemption needs a marker in the judge's input, not only a rule sentence (#1662)
Topics: board-and-github testing

Rule 06 already said "a card whose task line is cleared is exempt" (#968), but the Stop judge reads only the reply and the board snapshot; it could not see the line was gone, so it refused 3 stops for #1440. Tagging held cards `{grace}` in the snapshot (like `{p0-active}`, #589) gives it a fact to match.
