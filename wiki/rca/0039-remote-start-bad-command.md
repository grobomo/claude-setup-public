# 0039: remote start refused as "bad command" after the router began sending EFFORT
<!-- Index: RCA 0039: remote start refused as bad command when the router sends EFFORT to an older worker-ctl (#4036) -->
Found: 2026-12-29 CST, by the planner, from card dl-9e0088fd (part of #1728), issue #4036. Fix: this PR (router asks `caps` first).

Same incident as RCA 0038 (wiki/rca/0038-remote-ctl-bad-command.md, the manager's RCA with the live log counts, written in parallel). This PR builds 0038's choice B + C + D; this page adds the code-level cause chain seen from the worker's clone.

Evidence key: [code] = checked in this clone; [not checked] = needs the control key or the deployed env, which this worker has no access to (see "Not checked").

## Symptom
- [code] Since #4011 (commit 6c77ec7c5, merged 2026-12-29 02:35 CST) every remote start goes out as `start USER CARD low`: `route_start_mod().effort()` returns "low" when ROUTE_EFFORT is unset (tools/route-start, `effort()`), and launch() appends it (tools/route-cards-to-workers, `Router.launch`).
- [code] A worker-ctl copy from before #4011 has `"start": (2,)` in VERBS, so a third token fails `parse()` with `worker-ctl: bad command`, exit 2. The router turns that into `remote start rc=2` and the remote worker gets no run.
- [not checked] How many hosts still run the old copy, and how many starts failed. The installed copy is root-owned (/usr/local/libexec/claude-setup/worker-ctl) and only changes with a deploy.

## Timeline
- 2026-12-29 02:35 CST: #4011 merged: router and worker-ctl changed in one PR, but only the router side is live at once (it runs from the checkout); worker-ctl waits for a root deploy.
- Same day: the planner read the code and filed dl-9e0088fd.
- Fix: this PR. Any host is fine again from the next tick after merge, whatever its worker-ctl.

## Cause chain (5 whys)
1. Why no remote run? worker-ctl refused the start line as "bad command" (rc 2).
2. Why refused? The line has three tokens and the installed worker-ctl takes two (VERBS `start`).
3. Why three tokens? The router appends EFFORT whenever the effort rule gives a level, and the default is "low", so it is always there.
4. Why does the router not know what the host takes? There was no way to ask: the protocol had no version or capability verb, so the router assumed the host had the same code as main.
5. Why is that assumption wrong? The two halves ship differently: the router is live at merge, worker-ctl is root-owned and needs a deploy-fleet request (manager, sudo). Any change to the start line breaks starts in the gap.

## Why tests missed it
tests/test_remote_worker_effort.sh and tests/test_route_remote.sh test each side at main's version. No test ran the new router against the old worker-ctl, the pair that exists between merge and deploy.

## Why nobody noticed sooner
A refused start is a RuntimeError per card in the router log, like a busy host. No line or card named "worker-ctl refused this verb", so a version gap looks like an ordinary start failure.

## Options
A. Ask the host: a `caps` verb lists the start forms; send EFFORT only where listed. An old copy answers bad command to `caps`, so it gets the two-token start. Works now, no deploy needed. Chosen.
B. Retry once without EFFORT after a bad command. Also works, but doubles the start call each time on an old host and hides the gap.
C. Set ROUTE_EFFORT=off. Stopgap only: it also drops --effort for local runs (same rule for both).
D. Deploy worker-ctl first, always. Right in the long run, but the router cannot wait on a root step, and the next protocol change would hit the same gap.
Feature probing (ask what the other side supports, fall back if it does not answer) is the usual way to roll out a protocol change across two parts that deploy apart; the ssh protocol itself negotiates this way (RFC 4253, section 7, key exchange lists).

## Fix
- modules/remote-workers/worker-ctl: verb `caps` prints CAPS, one line per start form.
- tools/route-cards-to-workers: `host_caps()` asks once per host per run; `launch()` drops EFFORT when no caps line lists `[EFFORT]`, with a log line.
- Any "bad command" answer (rc 2) to any verb: one log line naming host and verb and one P0 card per host+verb (`bad_command()`; title check on the open cards, plus tools/board's twin check).
- Pinned by tests/test_remote_start_caps.sh (real worker-ctl main() as the ssh stub, in a new and an old shape).

## Not checked
- The worker-ctl copy on each remote host: run `caps` and `start USER CARD low` over the control key. Needs the control key (manager).
- The ROUTE_EFFORT value in the deployed claude-wake.env (outside this clone).

## Prevention
- Done: the caps probe; a new start form only goes out to a host that lists it.
- Done: a bad command answer opens a P0 card, so the next version gap is visible at once.
- Manager, after merge: file the deploy-fleet request for remote_workers so hosts get `caps` and the EFFORT start.
