# Lesson: an escalation that leaves the item in supply is a silent loop (#4293)
Topics: workers testing

A "record a row and keep offering" escalation re-offers the same item forever. Pair the alarm with a hold, and test that the next pick does not return it.
