# How to undo an assisted console session (customer steps) (#3642)
<!-- Index: Customer undo: remove the session's SSH key and access by hand (#3642, pin of #1199) -->

For you, the customer, after an assisted console session (steps in [assisted-console-run.md](assisted-console-run.md)). The session added one SSH key to your server. Do these steps, in order, to take away every access it used. Each step has a `Check:` line and an `Undo:` line. Code blocks are at most 38 columns, so they fit a phone. Placeholders in angle brackets: never write a real key or password on this page.

### 1. Find the key's KEYHASH12

Your approved change line was `change add-ssh-key ID KEYHASH12`. KEYHASH12 is its last word: 12 hex characters. Write it down.

Check: you have the 12 characters, from the line you approved.
Undo: nothing changed; this step only reads.

### 2. Remove the key at your provider

Open your provider's console, then its SSH keys list. Delete the key the session added: the one added on the day of the session (its fingerprint is in the key list; the 12 characters from step 1 are not shown there).

Check: the key is gone from the list after you reload the page.
Undo: add the same public key again in the same list (only if you want the helper back).

### 3. Remove the key from the server

Log in to your server, then list each key with its hash:

```
while read -r l; do
  printf '%s' "$l" | sha256sum |
    cut -c1-12
done < ~/.ssh/authorized_keys
```

The line whose output is KEYHASH12 is the session's key. Delete that line from `~/.ssh/authorized_keys` (the helper may also have used the root account: check `/root/.ssh/authorized_keys` the same way).

Check: run the block again; KEYHASH12 is not in the output.
Undo: paste the deleted line back into the file (keep a copy of it first).

### 4. Change your provider password

In your provider's console, open the account settings and set a new password. Use one you have never used elsewhere.

Check: log out and in again with the new password; the old one is refused.
Undo: set the old password again (not advised: the session may have seen it).

### 5. Remove the sub-user or token

If you made a sub-user or an API token for the session, delete it in the provider's console (users or tokens list).

Check: the user or token is gone from its list after you reload the page.
Undo: make a new sub-user or token; it gets new secrets, never the old ones.

### 6. Check the key is listed nowhere

Look at both places once more: the provider's key list (step 2) and the server (step 3).

On the server, run the block of step 3 again and read the 12-character results.

Check: the key is in neither list, and KEYHASH12 is not in the output.
Undo: nothing changed; this step only reads. If the key is still listed, redo step 2 or 3.
