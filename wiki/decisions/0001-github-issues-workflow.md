# 0001 Work from GitHub issues, unattended
<!-- Index: 0001 Work from GitHub issues, unattended -->

Date: 2026-12-05. Status: accepted.

## Context

The user wants to give Claude a running to-do list, disconnect from the server, and
check in occasionally. Communication should happen through GitHub, not an SSH session.
It must survive Claude crashing or getting stuck.

## Decision

- **One private GitHub repo per project.** `claude-setup` is the first.
- **Issues are the to-do list.** The user files issues; Claude works them.
- **One pull request (PR) per issue.** The user reviews the evidence and merges.
- **A systemd user timer** starts a fresh, headless Claude (`claude -p`) on a schedule
  (15 min proposed, not yet confirmed).
- **All state lives in GitHub** (issues, labels, comments, PRs), not in a long-running session.

## Why

- A long-running interactive session is fragile: if it dies, nothing restarts it, and its
  context fills up over days. In-session scheduling (`/loop`, CronCreate) dies with the
  session (**UNVERIFIED**, from memory).
- Starting fresh each run means a crash loses at most one run.
- systemd over crontab: catches up missed runs after reboot (`Persistent=true`), logs to
  journald, can run a failure handler (`OnFailure=`), and shows the next run time.

## Dev process per issue

1. Comment a plan: understanding, acceptance criteria, test plan. If unclear, label
   `needs-input` and wait.
2. Write a failing test first (proves the test checks something real).
3. Implement; iterate until tests pass. Max 5 attempts, then label `blocked` and explain.
4. Break the code on purpose; confirm tests fail; restore. (Tests must not be for show.)
5. QA end to end in a fresh AlmaLinux 10 container (podman).
6. CI (GitHub Actions) re-runs tests on the PR.
7. PR has an evidence section: criteria vs results, before/after test output, the
   deliberate-break result, QA output, CI link, any deviations from the request.
8. User merges. "Closes #N" closes the issue.

## Making sure it runs

| What fails | How it is caught | How the user hears |
|---|---|---|
| One run (crash, timeout) | `OnFailure=` posts the error to a "Claude status" issue | GitHub email |
| The schedule (timer, server, expired login) | Hourly GitHub Actions job checks the status issue's timestamp; opens an issue if older than 1 hour | GitHub email |
| Quality of work | CI on every PR, user review | PR page |

A system cannot report its own death, so an outside checker (GitHub Actions) watches it.
This is called a "dead man's switch". GitHub scheduled workflows may run late
(**UNVERIFIED**), so the threshold is generous.

## Safety

- Claude only acts on issues and comments written by the user.
- Runs use an allowlist of tools, not bypass mode.
- Repos to watch are found by the GitHub topic `claude-managed`.
