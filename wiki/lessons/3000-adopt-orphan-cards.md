# Lesson: when a create call half-fails, finish the half that worked, do not count it as none (#3000)
Topics: board-and-github testing

**Lesson:** an error line that names the made object (here "#N made but not on the board") is data: adopt it and count it, or the caller reports "found nothing" and workers stall (#1728).
