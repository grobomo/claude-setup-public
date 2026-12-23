# Lesson: a drift check must know about planned retirements, or it cries wolf (#2534)
Topics: monitoring
<!-- Index: Lesson 2534: retire list is not an orphan || check-unit-drift -->

An alarm that fires for something already planned (Phase 6 retire, #2148) trains people to ignore it. Read the plan file (read only) and print an info line instead of failing. Match the timer and its service by the shared name, and print once per name.
