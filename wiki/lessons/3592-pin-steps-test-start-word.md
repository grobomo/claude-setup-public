# Lesson: a "nothing started" grep over a steps file must skip gsu-file lines (#3592)
Topics: deploy-and-services testing

<!-- Index: Lesson 3592: the steps test's start check skips gsu-file lines -->

tests/test_queue_3512_steps.sh greps the steps file for `start|enable|systemctl|podman`. Pinning `start-console-session.sh` made a file name match "start". The check now looks only at non-gsu-file lines, which are the commands that run. Run the test after pinning any file whose name has one of those words.
