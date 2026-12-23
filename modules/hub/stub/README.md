# Hub stub

<!-- Index: Hub stub README || in-memory twin of the hub for tests -->

Part of the [hub module](../README.md) (plan: wiki/plans/rebuild-phase-1.md, part of #1728).

## Files

- `hub-stub.py`: an in-memory hub with the same routes as the real hub. It reads `../contract/hub-api.json`, keeps nothing on disk, and uses only the standard library. Other phases code against it.

## Run it

```
python3 modules/hub/stub/hub-stub.py \
  --socket /tmp/stub.sock --test-mode
```

`--test-mode` (or the env var `HUB_CLOCK_FILE`) turns on `/_test/advance` and `/_test/reset`. Any valid token is accepted and becomes the agent name.

## Check it

```
python3 -I tests/hub/test_contract.py \
  --target stub
```

The test starts the stub itself. The real hub must pass the same file.
