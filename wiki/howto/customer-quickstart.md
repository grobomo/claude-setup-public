# Customer quickstart: set up Claude on your own server (#1203)
<!-- Index: Customer quickstart (#1203) || set up Claude on your own server, step by step -->

Read [the terms and risks](../legal/terms-and-risks.md) first. First accept the GitHub invite we sent you (e-mail or the GitHub page), or the link will show "not found". Setup starts only after you accept the terms: write a comment on your setup issue page (the link we sent you). The first post of that issue has the lines `To accept, write one comment:` and, under them, the line to post, for example `I accept terms v2`. Copy that line and post it unchanged as one comment. This is typed on the GitHub page, not in the terminal app.

The Claude in this guide is your own: it runs on your server under your account. Your server never joins our fleet: no inventory entry, no admin key, no log forwarding to us. Only if you ask in writing.

## What you get
- Claude Code on your own VPS, set up the same way as ours: a normal user, key-only login, a hardening scan before and after.
- It can run commands as that user, edit files, and install packages you approve.
- It cannot touch your provider account, billing or other servers.

## What it costs
- A VPS from your provider: a small one (2 CPU, 4 GB RAM) is enough.
- A paid Claude plan (Pro or Max) or an API key from Anthropic, billed to you. A free Claude account cannot use Claude Code.
- Your time: about one hour.

## Data flows
Data flow: GitHub (your repos, your account)
Data flow: Anthropic API (your prompts and files Claude reads)
Data flow: log forwarding (off by default, only if you ask)

## Checklist
- A VPS you own. When you make it, pick AlmaLinux 10 from the provider's list of systems. VPS means "virtual private server": a computer you rent from a provider and reach over the internet. You need its IP address (four numbers with dots, like 203.0.113.5) and the user name to log in as (often `root`). Both are in the welcome email from your provider or on its control panel.
- A GitHub account.
- A Claude account (claude.ai).
- A phone (iPhone or Android).
- A backup of anything on the VPS you care about.

## Words used below
- Terminal app: an app where you type commands instead of tapping buttons. You type a line and tap Enter (the return key) to run it.
- Command: one line of text you type or paste into the terminal app.
- Prompt: the last line in the terminal app, ending in `$` or `#`. When you see it, the app is ready for the next command. The phone's prompt has no `@` in it (for example `~ $` or `localhost:~#`). The VPS's prompt has your user name, an `@` and the server name (for example `[root@myserver ~]#`). To tell where you are, look for the `@`.
- IP address: the address of your VPS on the internet, four numbers with dots, like 203.0.113.5.
- ssh: the tool that logs in to your VPS from the phone.
- Key: a pair of files that proves to your VPS that it is you, instead of a password.
- Passphrase: a password that protects the key on your phone.
- Harden: close the doors an attacker could use (password logins, unused services).

## How to copy and paste a command
Every command below is in its own grey box. Text in grey like `this` means: type exactly these letters, without the grey background. Rules:
- Copy one box at a time, never two at once. Do the boxes in order, top to bottom.
- After Enter, wait until the prompt comes back before the next box.
- Always paste. The only things you type are: step 5; the LOGIN edit in step 7b (you paste the box, then change one word: your new login name) and the new password you pick there; the OWNER edit in step 10 (you paste the box, then change one word); the `/exit`, `cd`, `claude -c` and `done` of the customer box routine in step 10; the `/exit` in step 11; and short answers such as `y`, `yes`, `n`, `q`, a passphrase, a password or a number. Phones like to change typing: a capital first letter, curly quotes, autocorrect. Pasting avoids that. If you type, check the line matches the box before you tap Enter.
1. In this page, long-press the text in the grey box, then tap Select all (or drag the handles to cover the whole box), then tap Copy.
2. Switch to the terminal app.
3. iPhone (iSH): tap the Paste button in the bar above the keyboard (the clipboard icon). Android (Termux): long-press the black screen, then tap Paste.
4. Tap Enter on the keyboard.

## Steps
Each step: what to do, what it does, what you should see, what to do if you see something else, and how to undo it. Long steps live in [set-up-new-vps](set-up-new-vps.md); this page links, it does not copy.

### Step 1: install a terminal app on your phone
iPhone: open the App Store, search for `iSH Shell`, and tap Get. Pick the app named "iSH Shell" (a black square icon). When it has installed, tap Open.

Android: open Google Play, search for `Termux`, and tap Install. Pick the app named "Termux" by "Fredrik Fornwall". When it has installed, tap Open.

Does: gives your phone a terminal app.
You should see: the app opens to a black screen with a line ending in `$` or `#` and a blinking cursor. This is the prompt. If a welcome text shows first, that is fine: the prompt is the last line.
If you see "not available for your device" on Google Play instead: the Google Play version needs Android 11 or newer and is an early ("experimental") build. Install Termux from F-Droid instead. F-Droid is a free app store for open-source apps. Open f-droid.org in your phone's browser and tap Download F-Droid. When the download is done, tap it to install. If the phone says installs from this source are blocked: tap Settings, turn on "Allow from this source", tap Back, then Install. Open F-Droid, search for Termux, tap Install. If you already installed Termux from Google Play, uninstall it first: two copies from different stores do not work together.
Undo: uninstall the app like any other app.

### Step 2: install the ssh tool in the terminal app
iPhone: copy the iPhone box. Android: copy the Android box. Paste it into the terminal app (see "How to copy and paste" above), then tap Enter.

iPhone (iSH):
<!-- ci-skip: runs only in iSH on an iPhone -->
```
apk add openssh-client
```

Android (Termux): paste the first box and wait for the prompt, then the second box.
<!-- ci-skip: runs only in Termux on Android -->
```
pkg upgrade -y
```

Android first box, Does: brings Termux up to date. On an old Termux, ssh installs but then does not start (a "library not found" error).
Android first box, You should see: many lines of text (it can take a few minutes), then the prompt again. If it asks about a config file (`Y/I/N/O/D/Z`), type `n` and tap Enter.
Android first box, If you see "temporary error" or "unable to fetch" instead: your phone is offline. Turn on Wi-Fi or mobile data and paste the command again.
Android first box, Undo: not needed (updates are safe to keep).

<!-- ci-skip: runs only in Termux on Android -->
```
pkg install openssh
```

Does: downloads and installs ssh and ssh-keygen.
You should see: several lines of text, then the prompt again. Termux may ask `Do you want to continue? [Y/n]` (more than once): each time, type `y` and tap Enter (a small `y` or a capital `Y` both work; tapping Enter alone also works).
If you see "temporary error" or "unable to fetch" instead: your phone is offline. Turn on Wi-Fi or mobile data and paste the command again.
Undo: iPhone `apk del openssh-client`; Android `pkg uninstall openssh`.

### Step 3: make a key on your phone
```
mkdir -p ~/.ssh
```
```
ssh-keygen -t ed25519 -f ~/.ssh/vps
```
Paste the first box, tap Enter, wait for the prompt; then the second box.
Does: makes a key pair: `vps` (secret, stays on the phone) and `vps.pub` (public, goes to the VPS).
You should see: `Enter passphrase`. Type a new passphrase and tap Enter. Write it down on paper: nobody can recover it. Do not leave it empty. Nothing shows while you type: that is normal. Type it again when it asks `Enter same passphrase again` and tap Enter. Then a square of random symbols (ignore it) and the prompt.
If you see `do not match` instead: the two passphrases differed; it asks again, type the same one twice.
If you see `Overwrite (y/n)?` instead: you already made the key earlier. Type `n`, tap Enter, and go on to step 4.
If you see "command not found" instead: step 2 did not finish. Do step 2 again.
Undo: `rm ~/.ssh/vps ~/.ssh/vps.pub`

### Step 4: check the key exists
```
ls ~/.ssh/vps.pub
```
Does: lists the public key file.
You should see: one line ending in `.ssh/vps.pub`. iSH shows `/root/.ssh/vps.pub`; Termux shows a longer line starting `/data/data/com.termux`. Both are right.
If you see "No such file or directory" instead: do step 3 again.
Undo: nothing to undo.

### Step 5: tell the phone where your VPS is
This is the one box you type yourself, with your own values: the `=` and `@` keys are on the number and symbol keyboard (tap `123`). Type a capital `S`, then `=`, then your login user name, then `@`, then the IP address, with no spaces, and tap Enter. Example for user root and IP 203.0.113.5 (use your own values from the provider's email: look for "Username" or "Login"; if it names none, use `root`):
<!-- ci-skip: the example address is not a real VPS -->
```
S=root@203.0.113.5
```
Does: saves the address in `S` so the next commands are short. It is forgotten when you close the app: if you close it, do this step again.
You should see: the prompt again, no message.
If you see "command not found" instead: there is a space somewhere, or the phone changed a letter. Type it again with no spaces and a capital `S`.
Undo: nothing to undo.

### Step 6: copy the key to the VPS
<!-- ci-skip: needs a real VPS -->
```
ssh-copy-id -i ~/.ssh/vps $S
```
Does: puts the public key on the VPS, so the next login uses the key. It asks once for the VPS password from your provider's email.
You should see: three things in order.
1. `Are you sure you want to continue connecting`: type `yes` and tap Enter.
2. The password question: paste or type the VPS password and tap Enter (nothing shows while you type).
3. `Number of key(s) added: 1`.

If you see "Permission denied" instead: the password or user name is wrong. Check the provider's email and do step 5 again.
- No password in the email: use "reset root password" on the provider's control panel.
- The provider allows only key login, or makes you set a new password at the first login: log in once with the provider's web console (a "console" or "VNC" button in the control panel), set the new password there, and repeat this step.
- The provider has a field for your public key when you create the VPS: paste this box, tap Enter, and it prints one line.
```
cat ~/.ssh/vps.pub
```
  Copy that one line (it starts with `ssh-ed25519`) into the provider's key field, create the VPS, and go on to step 7. You do not need the rest of this step.

If you see "Could not resolve hostname" or "usage:" instead: the app was closed and `S` is lost; do step 5 again.
If you see "Connection timed out" instead: the IP address is wrong or the VPS is off; check the provider's control panel.
Undo: not needed: the key alone lets nobody in without the secret half on your phone. To remove it anyway, see the Uninstall part below.

### Step 7: log in with the key
<!-- ci-skip: needs a real VPS -->
```
ssh -i ~/.ssh/vps $S
```
Does: logs in to your VPS with the key. From now on, the commands you type run on the VPS, not on the phone.
After the login, paste this second box and tap Enter:
```
grep PRETTY_NAME /etc/os-release
```
Does: prints the name of the system on the VPS.
You should see: `Enter passphrase for key`: the passphrase from step 3 (type it, tap Enter), then a welcome text and a new prompt with an `@` in it, which the phone's prompt does not have, for example `[root@myserver ~]#`. If the passphrase question does not come, that is fine too: the phone remembered it.
You should see after the second box: a line with `AlmaLinux 10`, for example `PRETTY_NAME="AlmaLinux 10.0 (Purple Lion)"`.
If you see "Permission denied (publickey)" instead: step 6 did not finish. Do step 6 again.
If you see another system name instead of AlmaLinux 10: stop and ask for help (below) before step 8.
Next: step 7b makes your own login. Do it before step 8.
Undo: type `exit` and tap Enter to go back to the phone.

### Step 7b: make your own login on the VPS
Claude must not run as `root` (the all-powerful account). Here you make your own login, which can use `sudo` (run one command as root, after typing your password). Paste these boxes in the same login as step 7 (the prompt still has `root@` in it), one at a time, each followed by Enter.
This is the one box you edit before pasting: replace the word LOGIN with the name you want (small letters only, not `root` and not `claude`, which is the separate account Claude runs in and the setup stops if you take it; long-press the text to move the cursor), then tap Enter.
<!-- ci-skip: runs as root on the VPS; tools/run-quickstart-ssh-steps runs it -->
```
N=LOGIN
```
<!-- ci-skip: runs as root on the VPS; tools/run-quickstart-ssh-steps runs it -->
```
useradd -m -G wheel $N
```
The next box asks for a new password for your login, twice. Pick one and write it down on paper: it is only for `sudo`; logins by ssh use the key.
<!-- ci-skip: runs as root on the VPS; tools/run-quickstart-ssh-steps runs it -->
```
passwd $N
```
<!-- ci-skip: runs as root on the VPS; tools/run-quickstart-ssh-steps runs it -->
```
D=/home/$N/.ssh
```
<!-- ci-skip: runs as root on the VPS; tools/run-quickstart-ssh-steps runs it -->
```
install -d -m 700 -o $N -g $N $D
```
<!-- ci-skip: runs as root on the VPS; tools/run-quickstart-ssh-steps runs it -->
```
K=~/.ssh/authorized_keys
```
<!-- ci-skip: runs as root on the VPS; tools/run-quickstart-ssh-steps runs it -->
```
install -m 600 -o $N -g $N $K $D/
```
The next box installs `tmux` (a tool that keeps your session alive on the VPS if your phone drops the connection; step 10 uses it). It prints a screenful of install text: that is normal.
<!-- ci-skip: runs as root on the VPS; tools/run-quickstart-ssh-steps runs it -->
```
dnf -y install tmux
```
Then type `exit` and tap Enter to go back to the phone. Do step 5 again, but with your new login name instead of the old one (`S=LOGIN@IP`, the same IP address), then paste the step 7 box. From here on, steps 8 to 10 and the Uninstall run as your new login.
Does: installs `tmux`, makes your login in the group `wheel` (the group that may use `sudo`) with its own password, and copies the key file of `root` to it, so the same key opens it, also a key you gave in the provider's key field.
You should see: `passwd` asks `New password` and `Retype new password` (nothing shows while you type) and ends with `all authentication tokens updated successfully`; the `tmux` box ends with `Complete!` and the other boxes print nothing. After the new login in step 7, the prompt shows your login name before the `@`, not `root`.
If you see `useradd: Permission denied` or `Permission denied` instead: you are not logged in as `root`. Stop and ask for help (below).
If you see `user 'LOGIN' already exists` instead: the name is taken. Do the first box again with another name.
If you see `Permission denied (publickey)` after the new login instead: a box above did not finish. Log in again as `root` (step 5 with `root`, then step 7) and paste the boxes again.
Undo: log in as `root` and paste `userdel -r $N` (the first box sets `N` again); the Uninstall below does not remove the login.

### Step 8: install Claude Code on the VPS
Paste these four boxes one at a time, each followed by Enter. Wait for the prompt after each. The first two print nothing: that is normal. The third box opens a viewer that fills the screen with the installer's text; it is not frozen. Reading it is optional: tap the keyboard, type the letter `q` (no Enter needed) to leave it, then paste the fourth box. If the screen stays stuck, close the app, open it again and start from step 7.
```
U=https://claude.ai/install.sh
```
```
curl -fsSL $U -o i.sh
```
```
less i.sh
```
```
bash i.sh
```
Does: downloads the installer, shows it so you (or someone you trust) can read it, then runs it.
You should see: after the fourth box, a few lines of progress, then the prompt again with no line containing the word `error`. A "Setup notes" warning that `~/.local/bin` is not in your PATH is normal: do not type the command it shows; step 9 takes care of it.
If you see "curl: command not found" or a line with `error` instead: stop and ask for help (below) with the step number and that line.
Undo: `rm -rf ~/.local/bin/claude ~/.local/share/claude ~/i.sh` (the last one is the downloaded installer)

### Step 9: check Claude Code works
```
claude --version
```
Does: asks Claude Code for its version number.
You should see: a version number such as `2.1.0 (Claude Code)`; any number is fine. Then go on to step 10.
If you see "command not found" instead: type `exit` and tap Enter (you are back on the phone), paste the step 7 box again, then repeat this step. A new login finds the new program. If step 7 fails, the app lost `S`: do step 5, then step 7.
Undo: nothing to undo.

### Step 10: harden the server
Your new VPS does not have our guide yet, so you fetch a pinned (fixed, checked) copy from the public web, read it, then Claude follows it. Paste these boxes one at a time (do not type them: the phone would turn the quote marks into curly ones), each followed by Enter. Most print nothing: that is normal. The first box starts a `tmux` session named `setup` (a screen that stays on the VPS), and everything after it runs inside it, so a dropped connection loses nothing. If you closed the app or lost the connection, log in again with steps 5 and 7, then paste the reattach box (it is after the customer box routine below): you are back in the same session, with Claude, the values and any box still running. Do not paste the first box again: it would start a second, empty session. The boxes need no root: only Claude's root changes do, and those stay your steps (the customer box routine, below). Keep this window open until Claude says it is done: hardening changes how you log in, and a closed window is the one thing that can lock you out.
<!-- ci-skip: starts tmux and needs a real terminal; tests/test_quickstart_tmux_drop.sh runs it -->
```
tmux new -s setup
```
The screen clears and a green bar with `[setup]` shows at the bottom: that is the session. Paste the next boxes inside it.
<!-- ci-skip: saves a value, nothing to run -->
```
A=https://raw.githubusercontent.com
```
This is the one box you edit before pasting: our setup issue page (the link we sent you) names the GitHub owner in its first line. Paste the box, then replace the word OWNER with that name (long-press the text to move the cursor), and tap Enter.
<!-- ci-skip: saves a value, nothing to run -->
```
B=OWNER/claude-setup-public
```
<!-- ci-skip: saves a value, nothing to run -->
```
V=37ef54e064fe914f10ae
```
<!-- ci-skip: saves a value, nothing to run -->
```
W=cc37ce9ba9879af184df
```
<!-- ci-skip: saves a value, nothing to run -->
```
P="V=$V$W B=$B"
```
<!-- ci-skip: saves a value, nothing to run -->
```
G=$A/$B/$V$W
```
<!-- ci-skip: saves a value, nothing to run -->
```
H=$G/wiki/howto/set-up-new-vps.md
```
<!-- ci-skip: downloads the guide, needs the network -->
```
curl -fsSL $H -o ~/set-up-new-vps.md
```
<!-- ci-skip: shows the guide, needs a terminal -->
```
less ~/set-up-new-vps.md
```
Read it if you like, then type `q` to leave it.
<!-- ci-skip: needs a Claude account and a real VPS -->
```
claude "follow ~/set-up-new-vps.md $P"
```
Does: fetches the guide from a pinned version, lets you read it, then your Claude follows it: [set-up-new-vps](set-up-new-vps.md). Claude first shows what it would change; say Yes to go on to the real changes. You paste the dry run box, and after you have read the dry run, the real run box.
You should see: the first time, Claude asks how to sign in: choose the option that says Claude account (your paid plan). Ignore the API key option. Then it shows a sign-in link. Do these in order: long-press the link and tap Open; sign in to your Claude account in the browser; tap Copy next to the code; switch back to the terminal app (it stays open in the background); long-press the black screen, tap Paste, tap Enter. Claude shows questions as a list with numbers. To choose, type the number next to your answer, or tap Enter for the highlighted one. If Claude first asks about a colour theme, tap Enter. If it asks whether to trust this folder, choose Yes. Claude asks before each command it runs: choose Yes, unless the question says it will delete your files or data; then choose No and ask for help. If unsure, choose No and ask for help. A "dry run" is a rehearsal that shows every change without making it. At the end Claude reports how many hardening rules fail before and after, in a line like `before: 7 failing; after: 2 failing`. Fewer failing rules is safer.
The customer box routine: when Claude shows a box marked [customer box], it stops and waits. Do these in order: (1) type `/exit` to leave Claude; (2) paste the box at the VPS prompt, and when `sudo` asks, type the password you chose in step 7b; (3) type `cd` and tap Enter; (4) start Claude again with `claude -c` (it picks up where you left off) and say `done`. The step 7b password goes only to the VPS prompt, never into Claude.
The reattach box, after a lost connection and a new login (steps 5 and 7). If it says `no sessions`, the VPS restarted: paste the boxes of step 10 again, starting with the first.
<!-- ci-skip: needs the session of the first box; tests/test_quickstart_tmux_drop.sh runs it -->
```
tmux attach -d -t setup
```
When Claude says it is done, type `exit` and tap Enter to end the session.
If you see the after count higher than the before count, or not lower while the before count is more than 0 instead: stop, change nothing, and ask for help (below). The server keeps working while you wait.
Undo: ask for help (below); we roll back with you, or restore your backup.

### Step 11: keep one Claude Code
Step 8 put a first copy of Claude Code in your home; step 10 put the signed package copy on the VPS. Keep the package. First type `/exit` and tap Enter to leave Claude, then paste these boxes one at a time, each followed by Enter. The first three print nothing: that is normal.
```
rm -rf ~/.local/bin/claude
```
```
rm -rf ~/.local/share/claude
```
```
hash -r
```
<!-- ci-skip: result depends on the VPS -->
```
command -v claude
```
Does: removes the step 8 copy and its files, makes the shell forget the old program location (`hash -r`; without it the shell still names the removed copy), then asks which copy a new login starts.
You should see: the line `/usr/bin/claude` (the signed package).
If you see nothing or a path under `/home/` instead: step 10 did not finish. Do step 8 again, then ask for help (below).
Undo: do step 8 again.

## Get help
Write a comment on your setup issue page (the same link we sent you; it is a GitHub page: tap the box at the bottom, type, tap Comment). Write one comment per stuck point: copy this box into it, then replace only N (the step number) and WORDS (the message you saw, in your words). Keep the other lines and the period after N as they are.
<!-- ci-skip: a comment form, not a command to run -->
```
Stuck at step N.
I saw this message, in my words:
WORDS
```
Do not paste keys or passwords. The file ending in `.pub` is the public half and is safe to share; never share the file without `.pub`. Terminal text can contain your IP address: describe the message in words instead of copying it.

## Uninstall
On the VPS (log in with step 7 first, and check the prompt has an `@` in it, like the VPS one, not the phone one), paste each box, then Enter:
```
rm -rf ~/.local/bin/claude
```
```
rm -rf ~/.local/share/claude
```
```
rm -rf ~/.claude ~/.claude.json
```
```
rm -f ~/i.sh ~/set-up-new-vps.md
```
```
rm -rf ~/vb
```
```
rm -rf ~/.config/claude-setup
```
If you did step 10, also paste these boxes (they ask for your login password; skip them if you did not do step 10). The first box keeps your own login: if you chose `claude` as its name in step 7b, the later boxes stop with "parameter null" and change nothing.
<!-- ci-skip: step 10 only, needs a real VPS -->
```
U=claude; [ $(id -un) = $U ] && U=
```
<!-- ci-skip: step 10 only, needs a real VPS -->
```
sudo dnf -y remove claude-code
```
<!-- ci-skip: step 10 only, needs a real VPS -->
```
R='ansible-core rhel-system-roles'
```
<!-- ci-skip: step 10 only, needs a real VPS -->
```
R="$R openscap-scanner"
```
<!-- ci-skip: step 10 only, needs a real VPS -->
```
R="$R scap-security-guide"
```
<!-- ci-skip: step 10 only, needs a real VPS -->
```
sudo dnf -y remove $R
```
<!-- ci-skip: step 10 only, needs a real VPS -->
```
Y=/etc/yum.repos.d/claude-code.repo
```
<!-- ci-skip: step 10 only, needs a real VPS -->
```
sudo rm -f $Y
```
<!-- ci-skip: step 10 only, needs a real VPS -->
```
rm -rf ~/.ansible
```
<!-- ci-skip: step 10 only, needs a real VPS -->
```
C=~/.config
```
<!-- ci-skip: step 10 only, needs a real VPS -->
```
rmdir --ignore-fail-on-non-empty $C
```
<!-- ci-skip: step 10 only, needs a real VPS -->
```
sudo loginctl disable-linger ${U:?}
```
<!-- ci-skip: step 10 only, needs a real VPS -->
```
sudo loginctl terminate-user ${U:?}
```
<!-- ci-skip: step 10 only, needs a real VPS -->
```
sudo userdel -r ${U:?}
```
Then type `exit` and tap Enter to go back to the phone. Check `S` is still set (`echo $S` prints your user and IP; if not, do step 5 again). Paste each box, then Enter. The first six remove the key lines from the VPS, so do them before the last box:
<!-- ci-skip: needs a real VPS -->
```
K=$(cut -d' ' -f2 ~/.ssh/vps.pub)
```
<!-- ci-skip: needs a real VPS -->
```
F=.ssh/authorized_keys
```
<!-- ci-skip: needs a real VPS -->
```
R="ssh -t -i $HOME/.ssh/vps $S"
```
The next box asks for your login password (the one from step 7b): type it and tap Enter. It removes the key line from the `root` login.
<!-- ci-skip: needs a real VPS -->
```
$R "sudo sed -i '\,$K,d' /root/$F"
```
<!-- ci-skip: needs a real VPS -->
```
$R "sed -i '\,$K,d' $F"
```
<!-- ci-skip: needs a real VPS -->
```
ssh-keygen -R ${S#*@}
```
```
rm -f ~/.ssh/vps ~/.ssh/vps.pub
```
Does: removes Claude Code, its settings, the two downloaded files, (step 10 only) the Claude Code package, its repo file, the `ansible-core`, `rhel-system-roles`, `openscap-scanner` and `scap-security-guide` packages that the guide and its scan installed, the `~/.ansible` folder (Ansible's own scratch files; the guide installs no collections there), the `~/.config` folder (only if it is empty: a folder with other files in it stays) and the `claude` account with its home, `~/vb` and `~/.config/claude-setup` from the VPS, the `vps.pub` key line from `~/.ssh/authorized_keys` of your login and from the one of `root` on the VPS, the VPS host key from the phone's `known_hosts`, and the key from the phone.
Stays: your own login from step 7b (and its password; remove it with `userdel -r` as in step 7b), the `tmux` package (step 7b added it; remove it with `sudo dnf -y remove tmux` if you do not want it), the `dnf-plugins-core` package (step 10 may only have added it; it is a small dnf helper that other tools use and the VPS may have had it before; remove it with `sudo dnf -y remove dnf-plugins-core` if you do not want it), the `/root/.ansible` folder (`sudo rm -rf /root/.ansible` removes it), root's `.ssh` folder and its `authorized_keys` file (they keep every key line except ours, since the folder may hold keys from your provider's key field or from you; to get rid of them, edit or remove them by hand) and the step 10 hardening, which is not undone here: key-only login and the other hardening changes stay on the VPS. Because passwords are off, the key line you removed was your way in; to log in again, add a key from your provider's console, or ask for help (below).
Check: on the VPS, `command -v claude` does not print a path under your home (`/home/...`). In both cases (with or without step 10) it prints nothing (an empty line is the good result) once the boxes above are done; `/usr/bin/claude` would mean the step 10 package is still there. The imported Claude Code signing key stays in the rpm key list (harmless, it only checks packages).
Undo: none; reinstall from step 8.

## For maintainers: sources (#1313)
- Termux Google Play is an experimental build (Android 11+), F-Droid/GitHub are the main sources, never mix sources: termux-app README, Installation.
- `pkg install openssh`: Termux wiki, Remote Access: https://wiki.termux.com/wiki/Remote_Access (shows `pkg install openssh`).
- `apk add`: iSH is Alpine Linux; the Alpine package manager page https://wiki.alpinelinux.org/wiki/Alpine_Package_Keeper documents `apk add PACKAGE`. The package `openssh-client` exists: https://pkgs.alpinelinux.org/packages?name=openssh-client . iSH has no separate docs site (docs.ish.app does not answer); its wiki is https://github.com/ish-app/ish/wiki and does not quote the command, so the Alpine pages are the source. Checked 2026-12-28.
- Termux Google Play build and F-Droid: Termux README, Installation: https://github.com/termux/termux-app#installation

## For maintainers: the CI check (#1206)
`tools/run-quickstart-blocks` runs every command block above, in order, in one shell with a throwaway HOME. A block preceded by `<!-- ci-skip: REASON -->` is skipped (needs a real VPS or account). CI runs it on AlmaLinux 10 and Debian 12 containers.
