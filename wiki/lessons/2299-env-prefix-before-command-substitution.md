# Lesson: VAR=x before a shell function does not reach a $(...) inside its arguments (#2299)
Topics: deploy-and-services workers

`VAR=x chk "name" "$(rc cmd)"` runs `rc cmd` first, without VAR, so the sensor saw no input and exited 1: a "sees pain" test passed for the wrong reason. Only the "healthy" checks failed and exposed it. Put the variable inside the substitution: `$(rc env VAR=x cmd)`. Also write one healthy case per sensor, not just the pain case.
