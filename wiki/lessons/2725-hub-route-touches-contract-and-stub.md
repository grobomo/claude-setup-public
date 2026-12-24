# Lesson: a new hub route is a contract change, so it also needs the stub and test_contract (#2725)
Topics: testing

The card listed routes.py, store.py, a migration and the README. But hub.py builds its route table from `modules/hub/contract/hub-api.json` and refuses to start without a handler for every route, the stub reads the same file, and `tests/hub/test_contract.py` fails if a route is never exercised or a declared event is never seen. So a new route means: contract (bump `version`, extend `doc`), hub handler, stub handler, a call in test_contract, and a `tools/local-tests.d` entry for the new test.

Check: `python3 -I tests/hub/test_contract.py --target hub` and `--target stub` both pass.
