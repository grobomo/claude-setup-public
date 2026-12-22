# 0173: Receptionist hand-offs become secretary tasks
<!-- Index: Receptionist hand-offs become secretary tasks || #2090 -->
Topics: secretary

Status: draft (#2090, part of #1728), for the user to review

## Context
The user asked (receptionist chat, 2026-12-22): will the receptionist chat go to the dispatcher instead of the secretary after the rebuild? The rebuild plan never named the receptionist. Today it hands chats to the secretary queue with `add-local`, and the manager session handles them.

## Options
1. Drop the receptionist; chat becomes a secretary task.
2. Keep it as its own role; its hand-offs become hub messages that make secretary tasks.
3. Send chats straight to the dispatcher.

## Choice
Option 2.

## Why
Live chat needs an answer at once, which a queued task cannot give. The receptionist is read-only and cheap, so it stays. Work it cannot do follows Flow A (a GitHub comment): hub message, then a secretary task with a due time from its priority. The dispatcher only places tasks, so it never takes chats. Nothing waits on a manager session. Built in Phase 5 with the secretary move.
