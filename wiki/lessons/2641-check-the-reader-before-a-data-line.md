# Lesson: before writing a data line a card dictates, read the code that parses it (#2641)
Topics: deploy-and-services

Card #2641 asked for retired-units.d lines `phase5-NAME.timer clock 1728`. The reader, install-continuous-work.sh, appends `.timer` itself (`systemctl --user disable --now "$n.timer"`), so that line would disable `phase5-NAME.timer.timer` and leave the old timer running, silently. The 40 existing files all use the bare name. Rule: for any config line a plan spells out, grep its reader first and copy the format the reader and its siblings use; say in the PR where you deviated.
