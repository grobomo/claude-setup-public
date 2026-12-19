# Lesson: a plan phase marked "Done <date>" must name its card or the planner re-proposes it (#1483)
Topics: planner plans

The planner's BUILT rule needs built/done/merged followed by a bare card number, so a date alone leaves the phase "unbuilt" and the same card is proposed forever. tools/check-plan-phases now WARNs on a phase item that starts with built/done/merged and has no #N. Write "built: #N".
