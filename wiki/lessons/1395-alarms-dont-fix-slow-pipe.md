# Lesson: an alarm on a slow pipe never made it faster; fix the step that is slow (#1395)
Topics: workers

Four times (#275, #818, #976, #1395) workers sat idle while cards waited, and each time the first answer was a new alarm or report line: "idle worker", "low busy share", "queue empty". The alarms fired correctly and the workers stayed idle, because nothing acted on them except me, by hand. What fixed it each time was a change to the pipe itself: the timer that pulls worker-ok cards into Now (#818), automatic queue refill (#976); next, the router starting the next card within a minute of a run end (#1464, in review). An alarm is useful only when it names an owner and a first action; for a throughput problem, measure where the time goes (#1350 will time each router step) and cut that step.

Check: for a new "workers idle" or "slow" alarm, ask "which step gets faster when this fires?". If the answer is "none, the manager reads it", file the pipe fix card first and the alarm second.
