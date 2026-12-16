# Lesson: pasta --map-host-loopback is the narrowest podman network for a loopback-only host app (#653)

A containerised browser had to reach an app that listens only on the host's 127.0.0.1. The options:

- `--network=none`: the app is unreachable.
- `--network=host`: works, but exposes every host port to the container.
- `--network=pasta:--map-host-loopback,ADDR`: own network namespace; the host loopback is reachable only through the one address ADDR (here 169.254.1.2).

- Rewrite a loopback URL to ADDR before passing it in.
- Check that the app accepts ADDR as the Host header.
- Test with podman stubbed (env var), since CI has no image.

Check: `python3 -I modules/comms-app/tests/test_snap_live_app.py` (T6a, T6g).
