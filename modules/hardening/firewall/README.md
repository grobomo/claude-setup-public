# hardening/firewall

Makes the server's firewall allow only what you need (default: ssh),
with a way back. Tool choice and sources:
wiki/decisions/0103-firewall-tool-firewalld.md. Policy on this
server: wiki/decisions/0019-firewall-public-zone-ssh-only.md.

Firewall in plain words: a list of doors that are open to the
internet. Fewer open doors, fewer ways in.

## Parts
- `manage-firewall.sh`: preflight, plan, apply, status and undo for the default firewalld zone.
- `tests/`: tests of the script against a fake `firewall-cmd`, plus a container test.

## First-time steps (RHEL family: AlmaLinux, Rocky, Fedora)

Have your provider's web console ready (the way back in).

    F=manage-firewall.sh
    sh $F preflight
    sh $F plan

1. Read the plan. It lists what will be removed from the default zone.
2. Apply (asks you to type `yes`):

       sudo sh $F apply

3. Within 3 minutes, log in again in a NEW ssh session. If it works
   nothing more is needed: the change is already saved. If you are
   locked out, wait: the firewall reloads the saved rules by itself.

Check any time: `sh $F status`.
Undo: `sudo sh $F undo` (puts back what apply removed, now and at boot).

Keep other services open: `FIREWALL_ALLOW="ssh https" sudo -E sh $F apply`.

## Safety
- Refuses unless ssh is on the allowed list.
- The 3-minute reload timer starts BEFORE anything changes; if it
  cannot start, nothing changes.
- Changes the live rules first; saves only after ssh is confirmed open.
  Any failure reloads the saved rules.
- What was removed is recorded in /var/lib/claude-firewall/removed.
- Never touches the ssh rule, never restarts firewalld.

## Limits
- Needs firewalld running and systemd (timer).
- Only the default zone. Rich rules and other zones are not touched.

## Tests
`tests/test_manage_firewall.sh` runs the script against a fake
`firewall-cmd` (safe anywhere; run by the local tests, and
a container job is proposed in the PR). The fake cannot prove
what real firewalld does, so the real test is one step on a real server.
