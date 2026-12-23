# Hub contract

<!-- Index: Hub contract README || hub-api.json, the one API source of truth -->

Part of the [hub module](../README.md) (plan: wiki/plans/rebuild-phase-1.md, part of #1728).

## Files

- `hub-api.json`: the single source of truth for the hub API. It holds the `version`, transport and auth headers, public routes, error codes, types (a JSON Schema subset), routes, and the epoch fence settings. Both the real hub and the stub read it, so their routes cannot drift.

## Rules

Changes are additive only: new routes and new optional fields, with `version` bumped. A breaking change needs a new file. The parent README lists what each version added.

## Check it

```
python3 -I tests/hub/test_contract_schema.py
python3 -I tests/hub/test_contract.py \
  --target stub
```

Run both from the repo root.
