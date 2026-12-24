# Lesson: a timer that was only a draft folds by deleting its units, since no installer copies them (#2620)
Topics: clock systemd
Before deleting unit files, grep for who installs them. The planner-run units were drafts (#2266) that nothing copied, so the fold could delete them outright, unlike ci-health (#2586), whose units had to stay while install-continuous-work.sh still copied them. A long job (here up to 1000 s) keeps the clock budget by starting as a detached transient unit (systemd-run --no-block, RuntimeMaxSec) under flock, so the manifest timeout stays 60.
