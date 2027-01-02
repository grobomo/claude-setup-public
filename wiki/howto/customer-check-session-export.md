# How to check the two export files of an assisted run (customer steps) (#4564)
<!-- Index: Customer export check: check the two session export files (#4564, pin of #1199) -->

For you, the customer, after an assisted console run (steps in [assisted-console-run.md](assisted-console-run.md), step 11). The helper sends you two files, one for the survey session and one for the change session, each with a value `export ok SHA256`. Do these steps once per file, in order, to see that the file is the one the helper made and that nothing in it was changed. Each step has a `Check:` line and an `Undo:` line. Code blocks are at most 38 columns, so they fit a phone. Placeholders in angle brackets: never write a real key or password on this page.

You need a terminal app that has `sha256sum` and `tar` (a computer, Termux or iSH). On a phone, step 1 has one box for Termux and one for iSH that copy the file into the app's home folder. If that does not work for you, use a computer: the steps are the same.

### 1. Save the file where the terminal can read it

Open your private setup issue and download the file (it ends in `.tar.gz`). Move it into one folder that you can reach from the terminal app. Then type `F=` and the file name (for example `F=survey.tar.gz`), and list the file:

```
ls -l "$F"
```

On a phone, copy the file into the app's home folder first (only your phone's browser saved it elsewhere). Termux, the first time it asks to allow files, tap Allow:

<!-- ci-skip: needs a phone with Termux -->
```
termux-setup-storage
cp ~/storage/downloads/"$F" ~
cd
```

iSH, when the file picker opens, pick the Downloads folder:

<!-- ci-skip: needs a phone with iSH -->
```
mkdir -p /mnt
mount -t ios . /mnt
cp /mnt/"$F" ~
cd
```

Sources: Termux wiki, "Termux-setup-storage" (the `storage/downloads` link); iSH docs, "Mounting" (`mount -t ios`). Not yet run on a phone (#4612). On a computer, skip both boxes; `F` may be a path such as `Downloads/survey.tar.gz`.

Check: the file is listed and its size is not 0.
Undo: delete the file (and its copy in the home folder); nothing else changed.

### 2. Compare its sha256 with the value

```
sha256sum "$F"
```

It prints 64 hex characters, then the file name. Compare them with the SHA256 in the helper's message (`export ok <sha256>`), character by character, at least the first 12 and the last 12.

Check: the 64 characters are the same as in the message. If they differ, stop: do not open the file and tell the helper.
Undo: nothing changed; this step only reads.

### 3. Unpack it into a new folder

```
D="check-$(basename "$F" .tar.gz)"
mkdir "$D" && tar -xzf "$F" -C "$D"
ls "$D"
```

`mkdir` refuses an existing folder, so nothing is overwritten.

Check: `ls` shows `SHA256SUMS`, `actions.jsonl` and `shots`.
Undo: delete the new folder (`rm -r "$D"`).

### 4. Run the SHA256SUMS check

```
cd "$D" && sha256sum -c SHA256SUMS
cd ..
```

Check: every line ends in `OK` and nothing says `FAILED`. A `FAILED` or `No such file` line means a part was changed or lost: stop and tell the helper.
Undo: nothing changed; this step only reads.

### 5. Read the action lines

Each line of `actions.jsonl` is one thing the helper did in your provider's console.

```
A="$D/actions.jsonl"
grep -o '"action": "[^"]*"' "$A"
```

Check: every line is something you approved. A line you did not approve: tell the helper at once and follow [customer-undo-assisted-session.md](customer-undo-assisted-session.md).
Undo: nothing changed; this step only reads.

### 6. Match the end of the log with your posted line

```
tail -n 1 "$D/actions.jsonl" |
  sed 's/.*"hash": "\(.\{12\}\).*/\1/'
```

It prints 12 characters: the start of the hash in the last log line.

Check: they are the same as HASH12 in the line you posted on your setup issue (`survey ok ID HASH12` for the survey file, `change done ID HASH12` for the change file). Use the line you posted, not a value that came with the file. If they differ, stop and tell the helper.
Undo: nothing changed; this step only reads.

Repeat steps 1 to 6 for the second file (type `F=` and its name again).
