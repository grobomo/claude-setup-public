# Lesson: `pgrep -f PATTERN` in a wait loop matches the loop itself (#271)

`until ! pgrep -f 'python3 tools/ship'; do ...; done` never ends: the loop's own `bash -c` command line contains the pattern, so pgrep always finds it. Nine such waiters piled up and kept running hours after the ship had finished. Anchor the pattern to the start of the target's command line: `pgrep -f '^python3 tools/ship'`. Or wait on a PID (`tail --pid=PID -f /dev/null`). Check: `ps -eo args | grep -c '[u]ntil ! pgrep'` is 0 once the target has exited.
