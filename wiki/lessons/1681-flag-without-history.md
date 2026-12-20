# Lesson: a switch that keeps no history cannot prove "on the whole window" (#1681)
Topics: shell-and-scripts testing

An acceptance check needs the past, not the present. tools/manager-off writes only the current end time, so a mid-window lapse leaves no trace. Fix: read spans from a log, and have the switch append to it. Also: null means "no data", never "met" or "missed".
