# Lesson: a fold is done when something calls the job, so report it by grep, not by memory (#2551)
Topics: systemd shell-and-scripts

A timer marked fold is only finished once a clock job file or a runner line carries its name. `tools/report-fold-progress` prints that per row, so a splitter starts from a list instead of hand greps (#2547).
**Lesson:** match whole words (grep -w) so a short name does not hit inside a longer one.
