# Lesson: a health sensor for a log must not write to that log, or a broken log feeds its own alarm (#2903)
Topics: pain
<!-- Index: Lesson 2903: log sensor stays out of its log -->

Other sensors (resource-oom) also write a master-log line when they raise. The master-log-health sensor does not: if the log is broken or the lock is stuck, its own line would spool or skew seq and keep the pain alive. Rule: a watcher of X raises through a channel that does not depend on X.
