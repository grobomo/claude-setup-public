# Lesson: when the journal window has no failed run, the master log still holds the job's own reason, so read it before falling back to info lines (#3597)
Topics: testing deploy-and-services

A unit can fail outside the journal window (or log the reason only through tools/master-log): the unit log then shows info lines such as "SKIP hook-denials: no source", which look like a reason but are not. Match the master-log subject by the unit name less ".service", "clock-" and "-run"/"-pass", read master.jsonl.1 then master.jsonl so the newest line wins, and point tests at a temp MASTER_LOG_DIR so they never read the live log.
