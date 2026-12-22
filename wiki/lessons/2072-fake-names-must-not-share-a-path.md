# Lesson: in a fake-based test, a script and its data file must never share one path (#2072)
Topics: testing

In the failover dry run the fake `epoch` script and the epoch data file were both `$W/epoch`. The first write failed with "Permission denied" (the file was an executable script, then overwritten). Give data files an extension (`epoch.txt`) and keep scripts bare. **Lesson:** when a fake fails with a strange error, list the temp dir and look for two things on one name.
