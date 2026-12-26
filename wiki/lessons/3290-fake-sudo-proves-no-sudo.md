# Lesson: to prove a script never runs sudo, put a fake sudo first on PATH that leaves a marker file, then assert the marker is absent (#3290)
Topics: testing

A script that only prints a sudo plan can regress into running it. Reading the output does not catch that; a fake `sudo` on PATH that touches a file does, with no root needed. See tests/runner/test_install_runner_units.sh.
