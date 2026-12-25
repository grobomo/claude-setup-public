# Set up watch group on a new node
<!-- Index: Set up watch group on a new node || peers file, forced-command key, beat unit apart from the checker, first beat, check-group-peers, quorum (#2804, #2827, part of #1728) -->

Each node beats to every other node and checks theirs. Plan: [watch-group.md](../plans/watch-group.md), failure list: [watch-group-choke-points.md](../plans/watch-group-choke-points.md). Parts: modules/deadman/README.md. Installing is a manager step (units, ssh keys). Nothing here needs more than your own user, except where it says so. Placeholders only: `USERSERVER`, `203.0.113.5`, `node-a`.

Run each step on the node named in it. "This node" = the one you are adding.

## 1. Peers file and GROUP_SELF
Source: modules/deadman/group-peers.example, modules/deadman/group-beat (header).

```
C=~/.config/claude-setup
mkdir -p $C
D=modules/deadman
cp $D/group-peers.example \
  $C/group-peers
```

Edit the copy: one line per node, `NAME SSH_TARGET GRACE_MIN`. Same file on every node; file order is the alert order. The file stays untracked.

List the main host (`GROUP_MAIN`) last. It only beats: no node lets it take the alerter role for another node, because it is not known to run the check (modules/deadman/deadman-check, `alerter`). So the first live VPS node in file order alerts.

```
node-a USERSERVER 20
node-b USERSERVER 20
```

In a real file `USERSERVER` is `USER@203.0.113.5` for that node. NAME is a short label: `^[a-z][a-z0-9-]{0,15}$`, e.g. `n1` or `node-a` (#2849). Never a host name, a dotted name or an IP: names go into GitHub comments and alert issues, so a host name there leaks where the watch group runs. `group-beat`, `github-beat` and `check-group-peers` refuse a bad NAME or `GROUP_SELF` with one stderr line and make no call; the GitHub check ignores a beat comment with a bad name. GRACE_MIN is the minutes of silence before an alert (modules/deadman/deadman-check, `group_peers`).

Set `GROUP_SELF` to this node's NAME in the env file of both units (step 4). `group-beat` skips that name; `deadman-check` never alerts about it.

## 1b. Check the peers file on each node
Source: modules/deadman/check-group-peers (#2803, #2823).

`group-beat` exits 0 in silence when the file is missing, so run this on each node after step 1 (and again after any edit). It reads the same file as the units (`GROUP_PEERS`, default `~/.config/claude-setup/group-peers`) and parses it with `deadman-check`'s own `group_peers()`.

```
export GROUP_SELF=node-a
python3 -I \
  modules/deadman/check-group-peers
echo $?
```

Expected: exit 0 and one line, `peers: N (a, b, c)`, for example `peers: 2 (node-a, node-b)`. N must be the number of nodes you listed, on every node.

On a problem it prints one line on stderr, starting `check-group-peers: `, and exits 1. PATH is the peers file path:

- Missing file: `check-group-peers: no peers file at PATH (group-beat would beat to nobody)`. Do step 1, or set `GROUP_PEERS`.
- Empty file (only blank and `#` lines): `check-group-peers: peers file PATH is empty (group-beat would beat to nobody)`.
- Duplicate peer: `check-group-peers: duplicate peer: NAME`. Two lines have the same NAME; remove one.
- Bad or repeated line: `check-group-peers: peers file PATH: K of N lines are bad or repeated`. A line was dropped: it does not have exactly three fields, or its GRACE_MIN is not a whole number. Fix the K lines.
- GROUP_SELF not listed: `check-group-peers: GROUP_SELF 'node-a' is not in PATH`. `GROUP_SELF` is unset or is not a NAME in the file; the quotes show what it was.

## 2. A key for beats (sender side)
Source: modules/deadman/group-beat (`ssh -T -o BatchMode=yes`).

```
ssh-keygen -t ed25519 -N '' \
  -f ~/.ssh/group-beat \
  -C group-beat-node-a
cat ~/.ssh/group-beat.pub
```

Keep the private key mode 0600. Pass it to `group-beat` with `GROUP_SSH="ssh -i ~/.ssh/group-beat"` (the beat unit's env file, step 4). Use one key per sender, so one stolen key names one NAME.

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
Source: modules/restore/units/deadman-check.service and .timer (the checker), modules/deadman/deadman-check (`run_group_beat`), wiki/plans/watch-group-choke-points.md entry 9.

Why apart: if one unit does both, one failure silences the beat and the check together, and no peer can tell which died. Entry 9 says keep them apart.

Catch: `deadman-check` runs `group-beat` itself after each check, when `modules/deadman/group-beat` is executable. So the checker unit's env file must point `GROUP_BEAT` at a path that does not exist. Then only the beat unit sends.

Checker env file (the unit's `EnvironmentFile`):

```
GROUP_SELF=node-a
GROUP_BEAT=/nonexistent
```

Beat unit: copy modules/deadman/group-beat.service.draft and modules/deadman/group-beat.timer.draft to `~/.config/systemd/user/` as `group-beat.service` and `group-beat.timer` (drop `.draft`). The service is a oneshot that reads `~/.config/claude-setup/group-beat.env` (`GROUP_SELF`, `GROUP_PEERS`, `GROUP_SSH`, step 1 and 2); the timer beats every 5 minutes. Test: tests/deadman/test_group_beat_units.sh.

Then:

```
systemctl --user daemon-reload
systemctl --user enable --now \
  group-beat.timer deadman-check.timer
```

`group-beat` exits 1 and prints one stderr line per peer it could not reach (`journalctl --user -u group-beat`). A node with no peers file exits 0 and sends nothing, so a missing file is silent: do step 1 first.

## 5. First beat and --status
Source: modules/deadman/deadman-check (`--status`), modules/deadman/group-beat.

Send one by hand from this node:

```
export GROUP_SELF=node-a
python3 -I modules/deadman/group-beat
echo $?
```

Expected: `0`, no stderr. A line like `group-beat: node-b failed (exit 255)` means ssh did not get in: check the target, the key and step 3.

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

States: `ok` (a beat inside GRACE_MIN), `late` (silent longer, an alert follows), `never` (no beat yet: not an outage, a fresh node does not alert). The line for the main host (`GROUP_MAIN`, default `main`) is read from its ping.

If a peer stays `never`: wrong NAME in the `--from` option (the beat lands under the wrong name), no peers file on the sender, or the beat unit is not running.

## Optional: turn the quorum on
Source: modules/deadman/deadman-check (`quorum_on`, `quorum_agrees`), modules/deadman/group-beat, modules/deadman/README.md (#2816).

Off by default. With it on, a node is alerted about a peer only when a majority of the other nodes also see that peer late, so one node with a broken network (which sees every peer late) raises nothing. It needs 3 or more nodes besides the main host; with fewer the setting is ignored.

The variable is `GROUP_QUORUM`, and only the exact value `1` turns it on. Add `GROUP_QUORUM=1` to the env file of both units (the checker env file and `group-beat.env`, step 4) on every node, all at once: it makes the beat line longer (`beat AT late=b,c`) and an older `deadman-record` refuses that. Then restart the units:

```
systemctl --user restart \
  group-beat.timer deadman-check.timer
```

Cost: if most nodes really fail at once, the last one left stays silent. Check: `grep -n GROUP_QUORUM modules/deadman/deadman-check modules/deadman/group-beat`.

## Move a node from the old pod-* names
Only for a node set up before the rename (#2851): its units and files are still called pod-*. Do it on one node at a time, in this order. Source: modules/deadman/group-beat.service.draft, group-beat.timer.draft, group-check.service.draft, group-check.timer.draft, group-peers.example.

```
cd ~/.config/systemd/user
systemctl --user disable --now \
  pod-beat.timer
systemctl --user stop pod-beat.service
mv pod-beat.service group-beat.service
mv pod-beat.timer group-beat.timer
```

If the node also has `pod-check.service` and `pod-check.timer`, disable them the same way and move them to `group-check.*`. In the moved files change every `pod-beat` to `group-beat` and `pod-check` to `group-check` (ExecStart path, Description, `Unit=` line).

```
mv ~/.config/claude-setup/pod-peers \
  ~/.config/claude-setup/group-peers
systemctl --user daemon-reload
systemctl --user enable --now \
  group-beat.timer
```

If `POD_PEERS` is set in an env file, point it at the new file name. An old `POD_*` variable still works: the wrapper modules/deadman/pod-beat copies each `POD_X` to `GROUP_X` when that is unset, then runs group-beat (and the old `pod-peers` file is used when there is no `group-peers`). New env files should use `GROUP_*`. Check: `systemctl --user list-timers` shows `group-beat.timer` and no `pod-*` timer, `check-group-peers` (step 1b) passes, and `journalctl --user -u group-beat` shows a beat with exit 0. Find a leftover: `grep -rn pod- ~/.config/systemd/user`.

## Done when
Every node shows every peer `ok` in `--status`. Stop `group-beat.timer` on one node for longer than its GRACE_MIN: the others show it `late` and exactly one of them alerts (the first in file order that is a live VPS node; the main host never takes the alerter role, so it goes last in the file). Start it again: they show `ok` and one "beats again" note goes out. Do this once, then leave it.
