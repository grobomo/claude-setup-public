# Lesson: pin a sender's inputs with a static scan plus an allowed list (#2727)
Topics: security testing

Before turning on a push, prove which data can reach it. A scan that fails on "file reads /messages AND calls a channel" catches the bug; an allowed list of push-capable files catches a new sender nobody reviewed. Check: add a `/messages` line to deadman-check with tools/run-mutation; the test fails.
