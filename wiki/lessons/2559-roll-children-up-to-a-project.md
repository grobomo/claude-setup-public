# Lesson: roll child cards up to their project by title, and test the window with a far date (#2559)
Topics: testing
A "(part of #N)" in a title is the only link between a child card, its PR and its project, so one helper maps any title to its project and every source goes through it. A fixed window (48 h) hides a deadline that is 5 days out; the test needs one date inside and one outside, and a mutation that restores the window must fail it.
