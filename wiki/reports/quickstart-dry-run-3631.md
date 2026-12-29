# Customer quickstart dry run on AlmaLinux 10 (#3631)
<!-- Index: Quickstart dry run (#3631) || one row per step, stuck points, proposed cards -->

Run 2026-12-28 in a rootless podman container (image quay.io/almalinuxorg/almalinux:10, AlmaLinux 10.3) as root. Part of #1199, before the user's own test (#1294). Kept outputs are files in the worker state dir `kept-output/` (names below; tools/keep-output).

| Step | Result | Kept output |
|---|---|---|
| 1 phone app | stuck: needs a phone | - |
| 2 ssh tool | stuck: needs a phone (iSH/Termux) | - |
| 3 key | not run: phone step | - |
| 4 check key | not run: phone step | - |
| 5 set S | not run: phone step | - |
| 6 ssh-copy-id | stuck: needs a real VPS and password | - |
| 7 login + os check | os check ok in container: AlmaLinux 10.3 | 20261228-121401-M8k17X.txt |
| 8 install Claude Code | stuck: `i.sh` ends "cannot execute: required file not found", exit 127 (curl and less exist; download and checksum pass) | 20261228-121402-OYSrpa.txt, 20261228-121403-Hyddpn.txt, 20261228-121406-f6QbEp.txt |
| 9 claude --version | stuck: "command not found" (follows from step 8) | 20261228-121414-3XISy4.txt |
| 10 harden | stuck: needs the OWNER name from the setup issue and a Claude login | - |
| Uninstall | all six boxes exit 0; `command -v claude` empty; nothing of ours left (only the image's default dotfiles) | 20261228-121449-K0jY30.txt .. 20261228-121452-90FH4B.txt |

## Step 8 detail
The 326 MB binary has the right ELF header and its loader `/lib64/ld-linux-x86-64.so.2` exists. Run through the loader (`ld-linux-x86-64.so.2 BINARY --version`) it prints `2.1.358 (Claude Code)`. Run directly (also after a copy to /tmp) the shell says "required file not found". The cause is not found. The host is the shared worker host with rootless podman on overlayfs, so a container quirk is likely, not a customer problem. It was not reproduced on a real VPS or VM, so I changed no quickstart text for it.

Update 2026-12-28 (#3867): the binary that `bash i.sh` installs (2.1.358, ELF 64-bit x86-64, dynamic) asks for the interpreter `/lib64/ld-linux-x86-64.so.2` (read from the program header). That path exists in the same rootless almalinux:10 container (`-rwxr-xr-x. 1 root root 937864`), and `claude --version` run directly there exits 0 and prints `2.1.358 (Claude Code)`: the "required file not found" above did not reproduce (details: `quickstart-step8-exec-check.md`, #3818). Newest quickstart-ci almalinux:10 job: success, run 52381009375, job 162021261865. No guide change needed, so no proposed card.

## Doc changes
None: no stuck point here can be fixed by a text change, and I did not invent one. Steps 1 to 7 and 10 need a phone, a real VPS, or accounts.

## Proposed cards (stuck points that need code or a real machine)
- "Dry-run step 8 on a real AlmaLinux 10 VM: does bash i.sh run the binary?" (to tell a container quirk from a real bug)
- "tools/run-quickstart-blocks: add a step 8 and 9 check that runs the installed claude, so a binary that cannot start is caught in CI"
- "Quickstart dry run: give worker hosts a throwaway VM with sshd so steps 5 to 7 can run"
