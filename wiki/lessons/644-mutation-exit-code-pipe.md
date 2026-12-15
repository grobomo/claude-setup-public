# Lesson: in a mutation check, the test command must exit with the suite's code, not a filter's (#644)

`tools/run-mutation ... -- bash -c 'suite | grep -E "FAIL|passed"'` printed a FAIL line yet reported NOT CAUGHT: the exit code of a pipeline is the last command's, and `grep` found a match, so it exited 0. Save the output to a temp file, grep it, then `exit` with the suite's own code.

Also from this card: a CSS gradient fills the whole box. To keep pause bars off the top and bottom edges, give the gradient layer a `background-size` (`center/100% 58.3% no-repeat`) and put the square's color on the same shorthand, rather than drawing a second gradient.

Check: the mutation that restores full-height bars now says CAUGHT (SO5 fails).

Source: GNU Bash manual, Pipelines (https://www.gnu.org/software/bash/manual/html_node/Pipelines.html: a pipeline exits with the last command's status unless `pipefail` is set), checked here: `bash -c 'false | true; echo $?'` prints 0; Material pause icon proportions from https://raw.githubusercontent.com/google/material-design-icons/master/src/av/pause/materialicons/24px.svg (path `M6 19h4V5H6v14zm8-14v14h4V5h-4z` in a 24 unit box).
