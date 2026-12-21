# Lesson: a watcher must not share the failure domain of what it watches (#1623)
Topics: deploy-and-services shell-and-scripts
<!-- Index: Lesson: a watcher must not share the failure domain of what it watches (#1623) -->

check-app-port.sh ran on the same server as the comms app. When RAM ran out, the app and its check died together, so nobody was told (#1620). A check is only worth its alarm if it fails for different reasons than the thing it watches: different host, different power, different network path.

What we did: `check-app-from-other-host` (modules/monitoring/heartbeat) runs on the second server and opens one `app-down` GitHub issue after 2 failed probes in a row. GitHub is a third party that notifies the owner, so the alarm path does not run through either server. Reusing the heartbeat issue pattern cost no new software.

Two details that keep it quiet: a state file counts fails in a row (a flap never reaches gh), and the open-issue query before creating means a lost state file cannot open a duplicate.

Check: for each alarm, ask "if the watched thing dies of cause X, does the watcher die too?" If yes for a likely X (RAM, power, the host itself), move the watcher.
