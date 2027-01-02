# Lesson: a reviewer must tell "not ready yet" apart from "wrong": a wait becomes a retry, never a fix the worker cannot do (#4798)
Topics: review
A fix line is a send-back. "CI not finished" in a fix line spent worker fix runs on PR 4248 that only time could answer. Check each deterministic finding: could a worker's push change it? If not, it is a retry or a hold. See wiki/rca/0196-protected-path-ok-no-owner.md.
