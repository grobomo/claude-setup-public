# Lesson: a "ram" stat in percent says how full a host is, not how big it is; a capacity rule needs the total (#993)

Card #993 asked the router to keep browser-check cards off hosts too small for `tools/check-comms-app-browser` (it needs 800 MB free). The card suggested the `ram` value from the #827 host stats. Reading `host_stats()` in `modules/remote-workers/worker-launch` showed `ram` is a used share (0-100 %). A 1 GB host at 40 % and a 16 GB host at 40 % look the same, so the rule could not be built on it. The fix added `mem_mb` (MemTotal in MB) next to it.

Second point: until every remote host runs the new worker-launch, its RAM is unknown. The router treats unknown as "too small" for browser cards only (fail closed), so such a card goes to a local worker instead of a host that would always skip the check. Other cards are not affected.

Check: before reusing a field for a new rule, read the code that fills it and write down its unit (percent, MB, kB). Ask "what does an old sender that lacks the field mean?" and pick the safe default on purpose.
