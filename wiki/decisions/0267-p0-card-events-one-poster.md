# 0267: P0 card close and needs-you notes: one poster, the clock job
<!-- Index: P0 card close and needs-you notes: one poster, the clock job || #3887, supersedes the close/needs-you part of 0262 -->
Topics: workers

Status: accepted (#3887, part of #1728). Supersedes the close and needs-you part of 0262 (not edited). 0255 stays.

## Context
Two posters wrote the same note on the P0 card: the router step split_event_notes (0262, #3801) and the clock job tools/post-p0-card-events (0255, #3685). Each close or needs-you move showed twice on #1728.

## Options
1. Keep the router step, drop the job.
2. Keep the job, drop the router's close and needs-you branches (chosen, manager decision).

## Choice
The job posts close and needs-you notes. The router drops the step split_event_notes with its PR lookup and seed state; it keeps split_event_note for worker flags (the job posts no flags). The job strips a trailing "(part of #N)" from the title, as the router did.

## Why
The job already has its own state, the PR lookup in one call, and no per-tick cost; the router step had run into its time cap. Tests/test_p0_card_events_once.sh proves one note per close across a router tick and a job run.
