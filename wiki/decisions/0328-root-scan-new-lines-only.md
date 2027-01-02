# 0328: the root scan flags only lines new since the merge base
<!-- Index: 0328 root scan new lines only || #4693, RCA 0169 -->
Topics: workers testing

Status: proposed; a human decides (it relaxes a security scan). Extends #4369.

## Context
RCA 0169: old lines on main blocked a PR that did not touch them.

## Options
- A (chosen): per file, a hit line is a finding only if it is not a hit line in the same file at the merge base. Strict for new or changed lines.
- B: narrow SECRET to value shapes. Weaker for new content (a real `password = hunter2` could pass); rejected.
- C: both. Same weakness as B.

## Why
A keeps the pattern strict and removes only what the worker cannot change. The base is origin/main only. With no merge base, every hit counts (fail closed; tested). A changed line counts as new, so a re-worded old hit is flagged.
