# Lesson: when the same gap comes back in reviews, check for it in the live data, not only in each test (#2992)
Topics: testing monitoring
<!-- Index: Lesson 2992 || daily guard.unruled check -->

Level 2 lines with no rule were capped at 1 by the rules layer, and three changes in a row missed it because each test wrote its own fake rules. A daily scan of the real log for level 2+ kinds without a rule catches every new case within a day, whatever style the test used. For a repeat line, check its "of" kind: "repeat" itself is never in a rules file.
