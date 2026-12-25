# 0227: The main user's pain readings go to its own state dir (#3116)
<!-- Index: 0227 Pain readings in user state dir || accepted, narrows the reader path of 0222 -->
Topics: security deploy-and-services workers

Status: accepted, 2026-12-25 (manager decision 0069, part of #1728). Narrows 0222: /run/pain-rewards stays the scorer's.

## Context
Each pain pass failed with PermissionError: the main user cannot write /run/pain-rewards, which 0222 keeps for the scorer alone.

## Options
1. User state dir (`$XDG_STATE_HOME/claude-setup/pain-readings`, 0700). Chosen.
2. /run/pain-inputs. Rejected: it is the responder's input area; readings would mix with it and the separation test forbids that.
3. Let the main user write /run/pain-rewards. Rejected: it undoes 0222; the scored party would write the score.

## Choice
Option 1. PAIN_REWARDS_DIR still wins when set; the clock job no longer sets it.

## Why
- Same user as the writer, so no root step and no new permission.
- Matches PAIN_DATA_DIR (#3109), which already uses the user state dir.
- The scorer's store keeps its own owner, as 0222 requires.
