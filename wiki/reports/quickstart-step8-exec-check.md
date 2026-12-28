# Quickstart step 8: does the installed claude start in an AlmaLinux 10 container? (#3818)
<!-- Index: Quickstart step 8 exec check (#3818) || does the claude that bash i.sh installs start in almalinux:10; part of #1199 -->

Run 2026-12-28 in rootless podman, image quay.io/almalinuxorg/almalinux:10 (AlmaLinux 10.3), as root. Follows the dry run in `quickstart-dry-run-3631.md`, which saw "required file not found" at step 8. Kept outputs are files in the worker state dir `kept-output/` (tools/keep-output).

## Result: the binary starts. The #3631 failure did not reproduce.

| Question | Answer | Kept output |
|---|---|---|
| Program interpreter of the installed binary | `/lib64/ld-linux-x86-64.so.2` (`readelf -l`, binary `~/.local/share/claude/versions/2.1.358`, ELF 64-bit x86-64, dynamically linked) | 20261228-125024-BniOLN.txt |
| Does that path exist in the container | yes: `-rwxr-xr-x. 1 root root 937864 /lib64/ld-linux-x86-64.so.2`, `ls` exit 0 | 20261228-125024-BniOLN.txt, 20261228-125116-PyzE1x.txt |
| `bash i.sh` exit code | 0 ("Installation complete!") | both |
| `claude --version` run directly: exit code | 0, prints `2.1.358 (Claude Code)` | both |
| Run through the loader (`/lib64/ld-linux-x86-64.so.2 BINARY --version`) | exit 0, same line | 20261228-125024-BniOLN.txt |

The second run (20261228-125116-PyzE1x.txt) used a bare image with no extra packages: only `curl -fsSL https://claude.ai/install.sh -o i.sh`, `bash i.sh`, `claude --version`. So the first run's extra `binutils` and `file` did not change the result.

## Newest quickstart-ci run on almalinux:10
Run https://github.com/grobomo/claude-setup-public/actions/runs/52336493479 (2026-12-28, job `quickstart (quay.io/almalinuxorg/almalinux:10)`, success). Its log has, for block 14 (step 8, `bash i.sh`) and block 15 (step 9):

    ok block 14
    2.1.358 (Claude Code)
    ok block 15

So CI on the same image agrees: the binary starts, version 2.1.358.

## Cause
None found, because the binary does start. The "required file not found" of #3631 is not reproduced here, on the same image and the same worker host, so it was not a property of the image or of the loader path (the interpreter exists).

## Not checked
- Not checked: why the #3631 run failed; test: rerun that run's exact commands (its kept outputs 20261228-121402-OYSrpa.txt and later) in a new container and diff against 20261228-125116-PyzE1x.txt. Likely lead: the install was cut or the container differed (for example a half-downloaded binary at the time).
- Not checked: a real AlmaLinux 10 VM (not a container); test: run steps 8 and 9 on a throwaway VM with sshd (needs a machine the worker does not have).
- Not checked: other installer versions than 2.1.358; test: rerun the bare command above after the installer ships a new version.
