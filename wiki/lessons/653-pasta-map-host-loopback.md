# Lesson: pasta --map-host-loopback is the narrowest podman network that still reaches a loopback-only host app, but it is not closed (#653, #701)

A containerised browser had to reach an app that listens only on the host's 127.0.0.1. The options:

- `--network=none`: the app is unreachable.
- `--network=host`: works, but exposes every host port to the container.
- `--network=pasta:--map-host-loopback,ADDR`: own netns; host loopback (all ports) via ADDR (here 169.254.1.2); outbound internet stays on (pasta NATs out).

- No pasta flag cuts outbound and keeps the loopback map. Checked `man pasta` (pasta 1.x on this machine): `-o/--outbound` only picks the source address; `--no-tcp`/`--no-udp` drop that protocol for the guest, and the loopback map is TCP, so it dies too. slirp4netns is not installed, and `man podman-run` lists no other mode. A real cut needs a firewall in the container netns (needs root/caps) or a host-side proxy for the one port.
- So treat the container as having internet. Keep it throwaway, cap-dropped, with no secrets mounted except the read-only cookie file.
- Rewrite a loopback URL to ADDR before passing it in.
- Check that the app accepts ADDR as the Host header.
- Test with podman stubbed (env var), since CI has no image.

Check: `python3 -I modules/comms-app/tests/test_snap_live_app.py` (T6a, T6g).
