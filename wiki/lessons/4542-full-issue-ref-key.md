# Lesson: key per-customer records by OWNER/REPO#N, never a bare issue number (#4542)
Topics: security

A bare #N is the same key for two customers whose setup repos each start at issue 1, so forgetting one would delete the other's lines (or a repeat check would skip a real record). The three acceptance tools now refuse anything but OWNER/REPO#N (exit 2, one line showing the form), so one shared log stays safe and a deletion removes exactly one customer.
