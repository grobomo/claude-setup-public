# 0352: sample host CPU, RAM, disk and PSI every minute; shed on PSI later
<!-- Index: 0352: host resource sampler || accepted, #5006 -->
Topics: monitoring

Status: accepted

## Context
#5006 (part of #1728): the user asked for live CPU, RAM and disk monitoring with automatic load reduction, CPU first, because workers sat idle behind the router's host_busy gate (load over 8 on 2 CPUs). Existing parts read the numbers only at a moment (host_busy, #735 cpu-load check) or over a hand-run window (tools/measure-cpu-load, #4185). Nothing keeps a per-minute history with per-group CPU, which the load RCA #4848 and any shedding rule need.

## Options
1. Load average only (what host_busy uses). Counts runnable and D-state tasks, so it mixes CPU and IO wait and lags (proc_loadavg(5)).
2. PSI "some" avg60 of /proc/pressure/cpu, memory, io: the share of time tasks waited on that resource (kernel Documentation/accounting/psi.rst, https://docs.kernel.org/accounting/psi.html). Already on here (modules/system/maintenance/enable-kernel-psi.sh) and read by tools/route_admission.py.
3. A daemon (node_exporter, netdata, atop): more to vet (rule 6), more RAM on a 2.4 GB host, and no shedding of its own.

## Choice
Record both 1 and 2, plus MemAvailable, disk free and the top 5 leaf cgroups by CPU (cgroup v2 cpu.stat usage_usec delta, https://docs.kernel.org/admin-guide/cgroup-v2.html). A small Python sampler in the 1-minute clock lane, no daemon. Later steps (shedding on CPU PSI, comms app view) read its latest.json. Shedding will use PSI, not load, because PSI measures waiting on CPU, which is what starves the workers; systemd-oomd uses PSI for memory the same way (systemd-oomd.service(8)).

## Why
Smallest new part, no install, no root, reuses files the kernel already keeps. Community check (rule 7): Reddit via broker (r/linuxadmin, 3 threads, community opinion): PSI under /proc/pressure is the recommended saturation signal and load average mixes in D-state (IO) tasks, matching option 2 over 1; atop is the usual recorder but is a daemon with a 10 min default interval; no thread gave a daemonless per-minute recipe. Weak evidence: the main thread is suspected AI-rewritten and promotes a product. Stack Exchange and a "github" search are still owed by the shedding step, before its thresholds are picked.
