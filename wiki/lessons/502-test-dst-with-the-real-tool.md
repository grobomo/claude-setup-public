# Lesson: test calendar math with the real tool on the DST dates (#502)

Projecting `next + k*period` drifts one hour across a daylight-saving change. Letting `systemd-analyze calendar --base-time=@EPOCH --iterations=N -- SPEC` expand the runs is exact. The test runs it with `TZ=America/Chicago` across 2027-03-14 and 2027-11-07 and checks every run is at local 00:00 (the day is 23 h, then 25 h). Parse the `(in UTC):` line, not the zone abbreviation (CST/CDT are ambiguous).

Gotcha: I reverted a mutation with `git checkout -- FILE` before committing, and lost the uncommitted work. Commit first, then mutate.

Check: `sh modules/monitoring/scheduled-jobs/tests/test_list_scheduled_jobs.sh` prints the two DST lines.

Source for the property names `RandomizedDelaySec` and `AccuracySec` (and the `RandomizedDelayUSec` / `AccuracyUSec` forms `systemctl show` prints): man page systemd.timer(5), https://www.freedesktop.org/software/systemd/man/latest/systemd.timer.html (sections "AccuracySec=" and "RandomizedDelaySec="). Calendar syntax: systemd.time(7); `systemd-analyze calendar`: systemd-analyze(1).
