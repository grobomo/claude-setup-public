# Use the hub API from a client
<!-- Index: Use the hub API from a client || one curl example per route family, errors, retries (#1908) -->

For Phases 2-4 code that talks to the hub (plan: wiki/plans/rebuild-phase-1.md, part of #1728). The contract file `modules/hub/contract/hub-api.json` is the truth: routes, request types, error codes. This page shows how to call each family. Every example below was run against a real hub in test mode (output pasted on #1908).

## Connect

The hub listens on a Unix socket (HTTP/1.1, JSON bodies), no TCP. Send your token in `X-Agent-Token`. With a tokens file the token maps to an agent and role; an unknown token gets 401. In `--test-mode` without a tokens file, the token text is the agent name.

Start a throwaway hub to try things:

```
D=$(mktemp -d)
S=$D/hub.sock
H=modules/hub/hub.py
python3 $H --socket $S \
  --db $D/h.db --test-mode &
```

Helpers used below: `g PATH` reads, `p PATH BODY` writes (`http://hub` is a dummy host; the socket does the routing).

```
C="curl -s --unix-socket $S"
C="$C -H X-Agent-Token:me"
g() { $C http://hub$1; }
p() { $C -d "$2" http://hub$1; }
```

## Route families

Health and time (no token needed). Use the hub's clock, not yours.

```
g /health
g /time
```

Tasks: create, read, list.

```
p /tasks '{"title":"t1"}'
g /tasks/t-1
g "/tasks?state=ready"
```

Leases: claim a task, keep it alive, finish or give it back. A second claim on a claimed task gets 409. An expired lease frees the task on the next call. Only the lease owner can change it (403 otherwise).

```
p /tasks/t-1/claim '{"ttl":60}'
p /leases/l-1/heartbeat '{"ttl":60}'
p /leases/l-1/complete '{}'
p /leases/l-1/release '{}'
```

`complete` takes an optional `result` object, for example `'{"result":{"ok":true}}'`. After `complete` the lease is gone, so `release` answers 404; use `release` instead of `complete` to give a task back.

Deadlines: `due_at` is Unix seconds.

```
p /deadlines '{"due_at":2000000000}'
g "/deadlines?due_before=2100000000"
p /deadlines/d-1/fire '{}'
```

Pain and cases: `state` is a compare-and-set: `expect` must be the case's current state or you get 409. Closing is its own route. A signal with a fingerprint that matches an open case merges into it (`signal_count` +1).

```
p /pain '{"kind":"stuck","text":"x"}'
g /cases
B='{"state":"runbook",
 "expect":"open"}'
p /cases/c-1/state "$B"
p /cases/c-1/close '{}'
```

Messages: `to` is required when reading.

```
B='{"to":"me","type":"n","body":"hi"}'
p /messages "$B"
g "/messages?to=me"
```

Verdicts: one per head sha (`approve` or `reject`).

```
B='{"sha":"abc1","verdict":"approve"}'
p /verdicts "$B"
g "/verdicts?sha=abc1"
```

Journal: a handoff is a journal entry of type `handoff`.

```
B='{"task":"t-1","type":"handoff"}'
p /journal "$B"
g "/journal?task=t-1"
```

Events: every write adds one event with a rising id. Long-poll: ask for events after the last id you saw, wait up to `wait` seconds.

```
g "/events?after=0&wait=30"
```

Status: a read-only summary (task counts, due deadlines, open cases, slots).

```
g /status
```

Expiry sweep (the clock calls this each tick; clients rarely need it):

```
p /_expire '{}'
```

## Retries and errors

Add `Idempotency-Key: KEY` to a write. If you retry after a timeout, the hub returns the first answer and writes nothing twice (run it twice: same task id both times). Build every retry on this.

```
C="$C -H Idempotency-Key:k1"
p /tasks '{"title":"t2"}'
```

Errors are `{"error":CODE,"field":NAME}`. Codes: bad_request, unknown_field, missing_field, wrong_type (400), unauthorized (401), forbidden (403), not_found (404), conflict (409), internal (500). Unknown fields are rejected, never ignored:

```
p /tasks '{"bad":1}'
{"error": "unknown_field",
 "field": "bad"}
```

If the hub is down you get a connection error: keep your write and retry with the same key.

## Need a new route?

Change the contract file and the stub first, in one PR, additive only (new routes or optional fields), then the hub. Never add a route to the hub alone. Check: `python3 -I tests/hub/test_contract.py --target stub` and `--target hub`.

## Exit tests

Run them from the repo root: `tests/hub/test_contract_hub.sh`, `tests/hub/test_claim_race.py`, `tests/hub/test_crash_safety.sh`, `tests/hub/test_backup_restore.sh`, and `tests/harness/run-all-scenarios --target hub`.
