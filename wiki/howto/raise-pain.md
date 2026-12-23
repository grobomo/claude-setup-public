# Raise pain: how an agent or sensor reports a problem (#1918)
<!-- Index: Raise pain: how an agent or sensor reports a problem (#1918) || Phase 3 step 8 -->

Pain is the one way a part of the system says "something is wrong" (plan: wiki/plans/rebuild-phase-3.md). You send a signal; the hub turns it into a case, and the pain responder runs the runbook, checks the sensor, and escalates to the user only if that fails (at most 3 user messages a day). Nothing raises pain live yet: Phase 5 wires it.

## What you send

- `--kind`: a kind from modules/pain/catalog.json (it picks the owner and runbook). An unknown kind becomes `unknown_kind` (owner manager, diagnose-only).
- `--source`: who you are, dotted, e.g. `sensor.ci`. The part before the first dot is the source family (storm and grouping rules use it).
- `--subject`: what is broken (a PR, a unit, a file). Optional.
- `--evidence`: short text, at most 2000 characters. Stored as data, never run.

Do not raise from inside the responder (`source` `pain.responder`): those never open a case.

## Worked example

On a throwaway stub hub (modules/hub/stub/hub-stub.py on a temp socket), the same problem raised twice:

```
S=/tmp/x/h.sock
export HUB_SOCKET=$S
tools/pain-raise --kind ci_failing \
  --source sensor.ci --subject pr-12
tools/pain-raise --kind ci_failing \
  --source sensor.ci --subject pr-12
```

Output, both times (the same fingerprint):

```
pain-raise: stored 3e79110dfd72
```

The hub then holds one case, not two (`GET /cases`):

```
"kind": "ci_failing", "state": "open",
"signal_count": 2,
"subjects": ["pr-12"]
```

## What happens if the hub is down

pain-raise retries for 2 min with the same idempotency key, then writes the signal to the spool (`$XDG_STATE_HOME/pain`) and exits 0. The next successful raise, or `tools/pain-raise --drain`, sends it; a spooled signal older than 24 h is dropped with a log line. Exit codes: 0 stored or spooled, 1 hub refused (bad field), 2 bad arguments.

## Sources

- tools/pain-raise (usage in its header), #1775.
- modules/pain/README.md, the catalog and responder.
- Unit draft: modules/pain/pain-responder.service.draft (not installed).
