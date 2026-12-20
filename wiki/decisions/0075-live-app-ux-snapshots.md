# 0075: live-app screenshots and a UX check inventory (#647)
<!-- Index: 0075: live-app screenshots and a UX check inventory (#647) -->

Status: accepted by the card (#647, from #626).

## Context
The user spotted by eye (#626) that the Manager block in Now had no card under it while every worker block did. Such inconsistencies are only found when someone looks. The card asks for regular looks, and a small list of checks that grows.

## Options
1. Run the checks in CI against fake data (take-screenshots). Does not see the live data: the Manager case came from real state.
2. A timer that opens the live app in headless Chrome and runs DOM rules from a list (chosen).
3. A vision model reads every screenshot. Costs tokens each run and gives vague results; kept for the manager's occasional Saw: line.

## Choice
Option 2: `tools/snap-live-app` (Playwright, as in take-screenshots.py; no new dependency) as a read-only viewer (only GET leaves the browser). One timer fires every 30 min; the tool itself runs when 6 h passed, or 30 min while a Verify card has the label `ux` (one place for the rule, testable). A failed check opens one card (label `ux`; `P2` and `comms-app` are not board labels) named after the check; no second card while that one is open. Newest 20 PNGs kept in the state dir.

## Why
DOM rules are cheap, exact and give the same answer every run. Dedup by check name stops a standing problem from filling the board. The PNG is not uploaded to GitHub (gh cannot); the card names its path on the server, where the manager reads it.

## Consequences
Playwright and Chrome must exist on the server for the timer (until then the unit fails visibly). The inventory page is the list; a test keeps it equal to the tool.
