# Lesson: cap the leaker AND protect the victim (#1621)
Topics: comms-app deploy-and-services

RCA 0031: a looping gh shim ate the RAM and the comms app died. Capping the leaker is half the fix; the victim needs protection too: `OOMScoreAdjust=-500` (kernel kills it last) and `MemoryMin=` below `MemoryHigh` (reclaim protection), see systemd.resource-control(5).

Gotcha: earlyoom `--avoid` matches the process comm (man earlyoom). The app runs as `python3 ...serve-comms-app.py`, so its comm is `python3` and the `serve-comms-app` avoid entry matches nothing today. The unit settings are the real protection.

Check: `cat /proc/PID/comm` before writing a name into a process-name list.
