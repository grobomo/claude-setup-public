# Plan: gsu steps that ask you questions (#107)
<!-- Index: gsu-ask: answer sudo prompts on your screen (#107) || approved, needs a sudo install -->

Ask (user, #107): gsu should run scripts that prompt for input, "however you need to make it work"; copying lines to run is tedious and error prone.

Status: done 2026-12-11 (built in v11, tests 42-45; installed, gsu is at v15 now).

## Today
Every gsu step runs with input from `/dev/null` in the background (claude-sudo-window.sh `run_one`), so a step that asks a question gets no answer and fails. Anything interactive becomes a `gsu-user-action` line the user must copy.

## Research (rule 7)
- Reddit (quarantined summary, r/linuxadmin): no direct threads; pointed to the standard tools (sudo I/O logs, sudoreplay). Community opinion, weak.
- Docs: `script(1)` from util-linux runs a command in its own terminal and can log only its output (`-O/--log-out`). Input logging (`--log-in`) would capture passwords typed with echo off, so we never use it. https://man7.org/linux/man-pages/man1/script.html
- Already installed: util-linux 2.40.2 (distro package; `rpm -qf`), so there is nothing new to vet.
- sudo's own I/O logging was rejected: steps run as root through gsu, not through sudo, and it would need a sudoers change.

## Design (gsu v11)
New plan line:

    $ gsu-ask CMD    run CMD as root; it may
                     ask you things; you type

- Runs in the foreground on the user's terminal through `script -q -e -f -O <log> -c CMD`, with the same clean environment and pinned files as `gsu-run`.
- Output is shown and saved to run.log, so Claude can watch it live. Typed input is never saved (only output; a prompt with echo on still shows what was typed, like any terminal).
- Before it starts, a box says "STEP n asks you questions: type the answers here".
- The stop file and time limit work the same: the watcher kills the step's process group.
- The audit counts it as a planned step, the same as gsu-run.
- `gsu-user-action` stays for things outside gsu (for example, logging in as another user).

## Tests (CI VM, as root)
- A step that reads a line gets the typed answer (input fed through a pty).
- Its output is in run.log; a typed secret (`stty -echo` prompt) is not.
- Exit code passes through; failure stops the rest.
- Stop file and time limit kill it.
- Mutants: input from /dev/null again; `--log-in` added.

## Install
New script version, so it needs a sudo plan (one `gsu-run` reinstall line with a pinned file hash), posted on #107 before the user runs gsu.

## Undo
Reinstall the previous script version.

## Prototype findings (2026-12-11, scratchpad/ask)
- Piped answers leak passwords into the log: all input arrives before `stty -echo`, so the pty echoes it. Tests must type after each prompt (Python `pty` driver), like a person.
- Driven that way: answer used, exit code passed through (`-e`), password not in the log.
- Killing `script` (TERM) ends its child too (it HUPs the pty session). Its rc is 0 then, so the runner's existing "stopped -> rc=1" rule is needed.
- A non-interactive `sh` gives a background job stdin /dev/null (POSIX), so the step must use an explicit `<&4` (a saved copy of the terminal input). The mutant without it got no answers.

## Status (2026-12-11)
- Built in v11: `run_one` uses `script -q -e -f -a -O` with input from fd 4 (`exec 4<&0` in `run_steps`).
- CI tests 42-45 in `tests/test_claude_sudo_window.sh`, typed by `tests/drive-pty.py`.
- Mutant (`</dev/null` instead of `<&4`) checked locally: no answers reach the step. The CI tests need root, so they run only on the CI VM.
- Next: sudo plan on #107 to install v11.
