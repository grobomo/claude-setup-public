# Plan: sshd hardening drop-in (decision 0016)
<!-- Index: sshd hardening drop-in (0016) -->

Status: waiting on user: apply on the server (the harden mode is built, last touched 2026-12-11; I could not confirm it was applied, /etc/ssh is unreadable to me). Audited 2026-12-16. Was: steps 1-4 done 2026-12-06 21:55 (CI green, break caught).
Was: draft (Claude, 2026-12-06). Build in CI only; the user
applies on the server (sudo), with a trial.

## Approach
Add a second mode to the existing, user-tested script instead of a
new script, so the trial/rollback code exists once:
    sh enable-ssh-key-only-login.sh harden   (writes 02-hardening.conf)
Rejected: copy the trial code into a new script (two copies drift);
split into a shared lib (bigger change to a script already in use).
Open: the script's name then undersells it. Rename later together
with the publish to the public repo (user OK needed there anyway).

## Steps (one at a time, CI between)
1. Tests first: container test expects `harden` to write the file,
   `sshd -t` to pass, `sshd -T` to show the 7 values, undo to remove.
   Run against the current script: must FAIL (proves the test).
2. Implement `harden` (+ `undo` covers both files). CI green on the
   matrix (alma 10.2, debian 12, alpine 3.20).
3. Deliberate break: bad keyword in the file -> `sshd -t` refuses,
   nothing reloaded, file removed.
4. README + changelog `planned`; sudo plan lines for the user:
   `sshd -T` before, apply with trial, `sshd -T` after, phone login.
