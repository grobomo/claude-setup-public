# keys/: public halves of Claude's per-server SSH keys

One key per server (`NAME.pub`), so one can be revoked without
touching the others. Only PUBLIC keys live here; the private halves
never leave the control server. Each file starts with an empty line,
so appending it to an authorized_keys file whose last line has no
newline cannot merge two keys into one broken line.

Used by: wiki/howto/set-up-new-vps.md (step 2).
Revoke: delete the line from the server's authorized_keys, and the
file here.
