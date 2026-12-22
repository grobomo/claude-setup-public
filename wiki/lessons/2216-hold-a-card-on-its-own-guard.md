# Lesson: ask the user for approval only when the step's own guard can pass (#2216)
Topics: security testing

A step script that refuses on a switch value (#2148 on board=shadow) cost two user gsu runs for a known no. Put the precondition in the queue as a narrow, regexed line (`# needs switch NAME=VALUE`), fail closed, and test it with a fake cutover for shadow, new and failing.
