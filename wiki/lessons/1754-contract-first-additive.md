# Lesson: ship the contract file and its schema test before the servers (#1754)
Topics: testing

A single machine-readable contract lets a stub, the real hub and the tests agree. Land it first in a tiny PR so parallel cards build on main early. Pick unique strings for mutations: `run-mutation` needs OLD to occur exactly once.
