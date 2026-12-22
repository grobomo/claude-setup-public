# Lesson: a shadow module nobody calls proves nothing (#2150)
Topics: testing workers
The replies shadow compare and ledger existed but no unit ran them, so day 1 of the shadow would have had nothing to compare. Fix: a tick script gated on the switch, plus a timer. Check: grep the unit and timer files for the caller of every new module before calling a phase done.
