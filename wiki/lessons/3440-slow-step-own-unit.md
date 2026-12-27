# Lesson: start a slow step as its own unit and cap the next step by the time left (#3440)
Topics: systemd
<!-- Index: Lesson 3440 slow step own unit || secretary pass -->

A pass with a hard RuntimeMaxSec must not run an open-ended step (L2, up to 330 s each). Start it with systemd-run as its own unit and do not wait; check is-active first so there is one at a time. Cap each later step by max-seconds minus elapsed, or the kill hits mid-step with no log line.
