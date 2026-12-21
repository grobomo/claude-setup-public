# Lesson: fixed machine text that says "merged" is still a result claim (#1698)
Topics: security shell-and-scripts

A name-based exemption lets a poster bypass the gate for any text it builds, including free text pasted in (the auto-review reason). Instead make the text carry its own evidence (here `Evidence: REPO#N`, checked by the gate) and exempt only voices that state no result. Gate before the side effects (relabel), so a refusal changes nothing.
