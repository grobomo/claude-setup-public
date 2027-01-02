# How to undo an assisted console session (customer steps) (#3642)
<!-- Index: Customer undo: remove the session's SSH key and access by hand (#3642, pin of #1199) -->

For you, the customer, after an assisted console session (steps in [assisted-console-run.md](assisted-console-run.md)). The session added one SSH key to your server. Do these steps, in order, to take away every access it used. Each step has a `Check:` line and an `Undo:` line. Code blocks are at most 38 columns, so they fit a phone. Placeholders in angle brackets: never write a real key or password on this page.

### 1. Find the key's KEYHASH12

Your approved change line was `change add-ssh-key ID KEYHASH12`. KEYHASH12 is its last word: 12 hex characters. Write it down.

Check: you have the 12 characters, from the line you approved.
Undo: nothing changed; this step only reads.

### 2. List the keys on your server

Log in to your server, then list each key with its KEYHASH12 and its two fingerprints (SHA256 and MD5):

```
while read -r l ||
      [ -n "$l" ]; do
  [ -n "$l" ] || continue
  h=$(printf %s "$l" | sha256sum)
  echo "${h:0:12}"
  echo "$l" | ssh-keygen -lf -
  echo "$l" | ssh-keygen -E md5 -lf -
done < ~/.ssh/authorized_keys
```

Each key prints 3 lines: the 12 characters, then its SHA256 fingerprint, then its MD5 fingerprint. The key whose first line is KEYHASH12 is the session's key. Write down the fingerprints printed below it. The helper may have used the root account: paste `sudo -i`, type your password, paste the same block again (it now reads root's file, `~` is `/root`), then type `exit`.

Check: you see KEYHASH12 and the two fingerprints under it.
Undo: nothing changed; this step only reads.

### 3. Remove the key at your provider

Open your provider's console, then its SSH keys list. Delete the key the session added: the one added on the day of the session (the provider's list does not show KEYHASH12: match the fingerprint shown next to KEYHASH12 in step 2).

Check: the key is gone from the list after you reload the page.
Undo: add the same public key again in the same list (only if you want the helper back).

### 4. Remove the key from the server

First type `K=` and your 12 characters from step 1 (for example `K=0123456789ab`), then paste this block. It removes the key whose hash is K, and keeps a full copy of the file as `authorized_keys.bak` first. If no key matches, it changes nothing. If your login cannot change the file, it prints `cannot change FILE: use sudo -i` and changes nothing:

```
: "${K:?set K first}"
f=~/.ssh/authorized_keys
if [ -r "$f" ] && [ -w "${f%/*}" ]
then
  : > "$f.new"; rm -f "$f.gone"
  while IFS= read -r l ||
        [ -n "$l" ]; do
    h=$(printf %s "$l" | sha256sum)
    if [ "${h:0:12}" = "$K" ]; then
      echo "$l" >> "$f.gone"
    else
      echo "$l" >> "$f.new"
    fi
  done < "$f"
  if [ -s "$f.gone" ]; then
    cp -p "$f" "$f.bak"
    chmod 600 "$f.new"
    mv "$f.new" "$f"
    rm -f "$f.gone"
    echo removed
  else
    rm -f "$f.new" "$f.gone"
    echo "no key matches K"
  fi
else
  echo "cannot change $f: use sudo -i"
fi
```

The helper may also have used the root account: paste `sudo -i`, type your password, type `K=` and your 12 characters again, paste the same block, then type `exit`. A `cannot change` line means your login cannot edit that file: use `sudo -i` as above.

Check: run the block of step 2 again; KEYHASH12 is not in the output.
Undo: the removed line is in `authorized_keys.bak`: paste it back into the file.

### 5. Remove the deploy account

The session also made a login named `deploy` on your server, with full `sudo` and no password. Removing the key in step 4 does not remove it. If your inventory sets another `vps_deploy_user` name, type that name instead of `deploy` on the first line. First log in with another sudo login (or open your provider's web console), so you keep a way in. Then paste this block. It stops with a message when you are logged in as that account:

```
U=deploy
if [ "$(whoami)" = "$U" ]; then
  echo "log in as another user first"
else
  sudo userdel -r "$U"
  sudo rm -f "/etc/sudoers.d/90-$U"
fi
```

If `userdel` says the account is in use, wait until its login has ended, then paste the block again.

Check: `id deploy` and `ls /etc/sudoers.d/90-deploy` both fail (no such user, no such file).
Undo: the helper reruns the `deploy_user` tag of vps-builder (only if you want the helper back).

### 6. Change your provider password

In your provider's console, open the account settings and set a new password. Use one you have never used elsewhere.

Check: log out and in again with the new password; the old one is refused.
Undo: set the old password again (not advised: the session may have seen it).

### 7. Remove the sub-user or token

If you made a sub-user or an API token for the session, delete it in the provider's console (users or tokens list).

Check: the user or token is gone from its list after you reload the page.
Undo: make a new sub-user or token; it gets new secrets, never the old ones.

### 8. Check the key is listed nowhere

Look at both places once more: the provider's key list (step 3) and the server (step 4).

On the server, run the block of step 2 again, and again after `sudo -i` (then `exit`), and read the 12-character results.

Check: the key is in neither list, and KEYHASH12 is not in the output.
Undo: nothing changed; this step only reads. If the key is still listed, redo step 3 or 4.
