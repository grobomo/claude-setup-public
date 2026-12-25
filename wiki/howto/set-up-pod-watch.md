# Set up pod watch on a new node
<!-- Index: Set up pod watch on a new node || peers file, forced-command key, beat unit apart from the checker, first beat (#2804, part of #1728) -->

Each node beats to every other node and checks theirs. Plan: [pod-watch.md](../plans/pod-watch.md), failure list: [pod-choke-points.md](../plans/pod-choke-points.md). Parts: modules/deadman/README.md. Installing is a manager step (units, ssh keys). Nothing here needs more than your own user, except where it says so. Placeholders only: `USERSERVER`, `203.0.113.5`, `node-a`.

Run each step on the node named in it. "This node" = the one you are adding.

## 1. Peers file and POD_SELF
Source: modules/deadman/pod-peers.example, modules/deadman/pod-beat (header).

```
mkdir -p ~/.config/claude-setup
cp modules/deadman/pod-peers.example \
  ~/.config/claude-setup/pod-peers
```

Edit the copy: one line per node, `NAME SSH_TARGET GRACE_MIN`. Same file on every node; file order is the alert order. The file stays untracked.

List the main host (`POD_MAIN`) last. It only beats: no node lets it take the alerter role for another node, because it is not known to run the check (modules/deadman/deadman-check, `alerter`). So the first live VPS node in file order alerts.

```
node-a USERSERVER 20
node-b USERSERVER 20
```

In a real file `USERSERVER` is `USER@203.0.113.5` for that node. NAME is `[a-z0-9-]`, 1 to 32 characters (modules/deadman/deadman-record). GRACE_MIN is the minutes of silence before an alert (modules/deadman/deadman-check, `pod_peers`).

Set `POD_SELF` to this node's NAME in the env file of both units (step 4). `pod-beat` skips that name; `deadman-check` never alerts about it.

## 2. A key for beats (sender side)
Source: modules/deadman/pod-beat (`ssh -T -o BatchMode=yes`).

```
ssh-keygen -t ed25519 -N '' \
  -f ~/.ssh/pod-beat \
  -C pod-beat-node-a
cat ~/.ssh/pod-beat.pub
```

Keep the private key mode 0600. Pass it to `pod-beat` with `POD_SSH="ssh -i ~/.ssh/pod-beat"` (the beat unit's env file, step 4). Use one key per sender, so one stolen key names one NAME.

## 3. Forced-command line (each receiver)
Source: modules/deadman/deadman-record (header), modules/deadman/README.md ("Forced-command key").

On every other node, add one line to `~/.ssh/authorized_keys` for this node's public key (copy the `.pub` text over first; here it is in `~/node-a.pub`). Options first, NAME = the sender's NAME (`--from` comes only from here, never from the sender). The backslash-newlines inside the quotes join into one line:

```
D=/opt/claude-setup/modules/deadman
K=$(cat ~/node-a.pub)
echo "command=\"$D/deadman-record \
--from node-a\",restrict $K" \
  >> ~/.ssh/authorized_keys
```

Set `D` to the clone path on that node. The result is one line, `command="..." ssh-ed25519 AAAA... comment`. `restrict` turns off pty and forwarding; the command the client asks for is never read, so a stolen key can only store a `beat AT` line under its own NAME.

Check the file mode: `~/.ssh` 0700, `authorized_keys` 0600.

## 4. Two units: beat apart from checker
Source: modules/restore/units/deadman-check.service and .timer (the checker), modules/deadman/deadman-check (`run_pod_beat`), wiki/plans/pod-choke-points.md entry 9.

Why apart: if one unit does both, one failure silences the beat and the check together, and no peer can tell which died. Entry 9 says keep them apart.

Catch: `deadman-check` runs `pod-beat` itself after each check, when `modules/deadman/pod-beat` is executable. So the checker unit's env file must point `POD_BEAT` at a path that does not exist. Then only the beat unit sends.

Checker env file (the unit's `EnvironmentFile`):

```
POD_SELF=node-a
POD_BEAT=/nonexistent
```

Beat unit: copy modules/deadman/pod-beat.service.draft and modules/deadman/pod-beat.timer.draft to `~/.config/systemd/user/` as `pod-beat.service` and `pod-beat.timer` (drop `.draft`). The service is a oneshot that reads `~/.config/claude-setup/pod-beat.env` (`POD_SELF`, `POD_PEERS`, `POD_SSH`, step 1 and 2); the timer beats every 5 minutes. Test: tests/deadman/test_pod_beat_units.sh.

Then:

```
systemctl --user daemon-reload
systemctl --user enable --now \
  pod-beat.timer deadman-check.timer
```

`pod-beat` exits 1 and prints one stderr line per peer it could not reach (`journalctl --user -u pod-beat`). A node with no peers file exits 0 and sends nothing, so a missing file is silent: do step 1 first.

## 5. First beat and --status
Source: modules/deadman/deadman-check (`--status`), modules/deadman/pod-beat.

Send one by hand from this node:

```
export POD_SELF=node-a
python3 -I modules/deadman/pod-beat
echo $?
```

Expected: `0`, no stderr. A line like `pod-beat: node-b failed (exit 255)` means ssh did not get in: check the target, the key and step 3.

Then, on every node, within one beat (about a minute):

```
python3 -I \
  modules/deadman/deadman-check \
  --status
```

One line per peer: `NAME MINUTES STATE`. Expected:

```
node-a 0 ok
node-b 1 ok
```

States: `ok` (a beat inside GRACE_MIN), `late` (silent longer, an alert follows), `never` (no beat yet: not an outage, a fresh node does not alert). The line for the main host (`POD_MAIN`, default `main`) is read from its ping.

If a peer stays `never`: wrong NAME in the `--from` option (the beat lands under the wrong name), no peers file on the sender, or the beat unit is not running.

## Done when
Every node shows every peer `ok` in `--status`. Stop `pod-beat.timer` on one node for longer than its GRACE_MIN: the others show it `late` and exactly one of them alerts (the first in file order that is a live VPS node; the main host never takes the alerter role, so it goes last in the file). Start it again: they show `ok` and one "beats again" note goes out. Do this once, then leave it.
