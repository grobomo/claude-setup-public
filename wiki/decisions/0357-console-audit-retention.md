# Decision 0357: console audit lines stay out of the host journal (#5409)
<!-- Index: Decision: console audit retention, box-only rsyslog socket || #5409, proposed -->
Topics: security wiki-and-docs

Status: proposed

## Context
Console action lines reach the host journal and /var/log/messages through the mounted /dev/log; neither has an age limit matching retention_days. See [the plan](../plans/console-audit-retention.md).

## Options
- 1: host-wide journald MaxRetentionSec: cuts every service's journal, leaves /var/log/messages.
- 2: box-only rsyslog socket as /dev/log, forwards to the log host, writes nothing locally.
- 3: journald namespace with its own MaxRetentionSec: does not cover the syslog file.

## Choice
Option 2, plus a log host age rule.

## Build cards
1. Box-only socket and mount change. 2. Log host age rule. 3. Old lines: let age out, or a manager vacuum. 4. Record the unknowns on the card.

## Why
No local copy exists, so none can outlive retention_days; the host journal keeps its 0015 lifetime.
