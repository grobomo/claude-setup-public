# How to take, check and restore a VPS backup before step 10 (customer steps) (#4552)
<!-- Index: Customer backup: snapshot, check and restore your VPS before step 10 (#4552, pin of #1199) -->

For you, the customer. Do this before step 10 (harden the server) of [the quickstart](customer-quickstart.md): the terms say to keep your own backups ([terms and risks](../legal/terms-and-risks.md)). Parts 1 and 2 use your provider's control panel and need no command. Part 3 is only for a VPS that already holds data you care about. Each step has a `Check:` line and an `Undo:` line. Code blocks are at most 38 columns, so they fit a phone. Menu words differ between providers: if a word here is not on your screen, pick the nearest one (snapshot, image, backup) and tell us which word differed.

## Part 1: take a snapshot

### 1. Make the snapshot

Open your provider's console, then the page of your VPS. Find the snapshot (or backup, or image) menu and make a new snapshot. A running VPS is fine.

Check: the snapshot shows in the list with the state "ready" or "available" (it can take some minutes).
Undo: delete the new snapshot from the same list.

### 2. Name it with the date

Give the snapshot a name that holds today's date and the words before step 10, for example `2026-12-31-before-step-10`. If the console only lets you name it when you make it, delete it and make it again with the name.

Check: the list shows the name with the date.
Undo: rename it back, or delete it.

### 3. Check the list shows it

Reload the page, then open the snapshot list again.

Check: after the reload the snapshot is still listed, with a size above zero and a time of today.
Undo: nothing changed; this step only reads.

### 4. Delete the snapshot when you need none

Once the VPS runs well after step 11 and you need no way back, delete the snapshot: your provider may bill for it every month.

Check: the snapshot is gone from the list after you reload the page.
Undo: a deleted snapshot cannot be brought back; make a new one (step 1) from the VPS as it is now.

## Part 2: restore

### 5. Restore from the snapshot

In your provider's console, open the snapshot list, pick the snapshot from step 2 and choose restore (or "rebuild from snapshot"). This puts the VPS back as it was when you made the snapshot. Everything made since then is lost.

Check: the VPS shows "running" again; log in as in quickstart step 7 and run `ls ~` to see your files.
Undo: before you restore, make a second snapshot (step 1) of the VPS as it is now; restore that one to come back.

### 6. Or rebuild from the provider's image

If there is no snapshot, or the restore fails: in the console choose rebuild (or reinstall) and pick the same system image you used the first time. This erases the disk. Then your own data comes from Part 3 (step 8), if you made it.

Check: the VPS runs a fresh system and you can log in with the root login your provider shows.
Undo: none: a rebuild erases the disk. Do it only when step 5 cannot be done.

### 7. Start again from the right quickstart step

After a restore from the snapshot of step 2: your VPS is as it was before step 10, so start again at step 10.

After a rebuild: the new VPS has none of your keys, so do quickstart step 5 again (steps 3 and 4 are on the phone and stay as they are). Then paste this box. It makes the phone forget the old host key of this address:

```
ssh-keygen -R ${S#*@}
```

Then go on with quickstart step 6, which copies the key again. The rebuild is why the host key is new: at the ssh question, match the fingerprint with the one your provider's console shows, if it shows one.

Check: the quickstart step you started at works as written there.
Undo: nothing changed; this step only reads.

## Part 3: one copy of your data on the phone (only if the VPS holds data)

Paste these boxes on the phone, not on the VPS: if you are logged in, type `exit` first. They need `S` from quickstart step 5.

### 8. Copy your home folder to the phone

First box: names the file, with today's date.

```
B=~/vps-$(date +%F).tgz
echo "$B"
```

Second box: sets `T` to the ssh command with your key and `S`.

```
T="ssh -i ~/.ssh/vps $S"
```

Third box: copies your home folder over ssh. It prints nothing while it works; a big folder takes minutes.

```
$T 'tar czf - -C "$HOME" .' > "$B"
```

Check: paste `ls -l "$B"` and `tar tzf "$B" | head`: the size is above zero and the second box lists your files.
Undo: paste `rm -f "$B"` to delete the copy from the phone.

### 9. Put the copy back

Log in again as in quickstart step 7, leave the VPS with `exit`, then on the phone paste these three boxes, in order. They work in a new terminal session too: nothing from step 8 needs to be left over.

First box: sets `B` to the newest copy on the phone and prints its name. Check the date in the printed name: it must be the day of the copy you want back.

```
B=$(ls -t ~/vps-*.tgz | head -1)
echo "$B"
```

Second box: sets `T` again.

```
T="ssh -i ~/.ssh/vps $S"
```

Third box: writes the files into your home folder on the VPS and overwrites files of the same name:

```
$T 'tar xzf - -C "$HOME"' < "$B"
```

Check: log in and run `ls ~`: your files are back.
Undo: files that were overwritten are not kept: restore the snapshot of step 5 instead.
