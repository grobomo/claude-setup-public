# Lesson: split a "no answer" count by the state of the thing asked about (#2662)
Topics: board-and-github testing

A raw "248 of 249 unanswered" count mixed asks on closed cards with asks on live ones, so it could not tell "too many questions" from "asking on cards that moved on". Before reading a big count as a problem, split it by the state of its subject (here: Waiting on user, open, closed), and keep the old total so the parts can be checked to add up.
