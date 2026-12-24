# Lesson: one shared regex for a rule, or each parser drifts (#2684)
Topics: comms-app

Three tools had their own "is this an ask" check, so they disagreed with the comms app (a CRLF comment, a marker quoted mid-line). Import the one rule (ask_rules.ASK) and test that the objects are the same, plus one CRLF and one mid-line case per tool.
