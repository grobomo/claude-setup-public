# Lesson: a wrapper that runs on every call must not import heavy modules (#1625)
Topics: shell-and-scripts deploy-and-services
<!-- Index: Lesson: a per-call wrapper must stay light (#1625) || gh shim: subprocess/random/secrets imports cost ~70 ms of ~110 ms per gh call -->

The gh shim (#820) runs before every gh call from every poller. Measured here: bare Python start 40 ms, shim 160 ms, of which `import gh_limit` was 78 ms (`python3 -X importtime`: subprocess 25 ms, random 18 ms via `secrets` in atomic_write, re 26 ms). On a 2-CPU host with hundreds of calls an hour that is a visible CPU share (P0 #1420 host-busy).

Rule: in a wrapper that wraps many short calls, check `-X importtime` before adding an import; import lazily inside the rare path (retry, jitter), use `os.fork`/`execv` instead of `subprocess`, `os.urandom` instead of `secrets`. Test it: count the module in the importtime output.
