# Lesson: before naming a remote run with a new key, check what the remote side accepts: worker-ctl takes digits only, so a remote pin-step runs under the card number (#3639)
Topics: workers

Locally a pin-step run is keyed `pin-step-N` (its own files). The remote path (worker-ctl, worker-launch) validates CARD as digits and reports `"card": int`, so a `pin-step-N` key would be refused there and need a deploy to every host. Instead the router sends `start WORKER N` (the same path as a route) and maps the result back to `pin-step-N.out` here. Safe because worker-ctl refuses a second run for a busy worker.

Check: grep CARD_RX in modules/remote-workers before inventing a key.
