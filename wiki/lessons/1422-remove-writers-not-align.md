# Lesson: when stores keep drifting, remove writers instead of aligning them (#1422)
<!-- Index: Lesson 1422: remove writers instead of aligning them -->
Topics: workers board-and-github

RCA 0014 (#219) tied one writer to the board and saw drift return with about 7 stores. Alarm fixes that only move a threshold (#1067, #1368) never define a fault. Pick one source of truth, make the rest read it, and define alarms as faults against it (ADR 0124).
