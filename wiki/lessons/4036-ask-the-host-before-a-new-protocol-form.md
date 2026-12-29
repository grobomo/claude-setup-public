# Lesson: when two halves of a protocol deploy apart, the sender asks what the receiver takes before it sends a new form (#4036)
Topics: workers deploy-and-services

The router is live at merge; worker-ctl on a remote host changes only with a root deploy. #4011 changed both in one PR, so between merge and deploy every remote start carried a token the old worker-ctl refused. Testing each side at main's version could not see it: the pair that breaks is new sender + old receiver.

- Give the receiver a `caps` (capabilities) verb and send a new form only where it is listed; no answer means the old form. An old copy refusing `caps` is itself the "old" signal.
- Test the new sender against an old-shaped receiver (tests/test_remote_start_caps.sh patches the real worker-ctl into its old shape).
- Make a refusal loud: one log line and one card per host+verb, not a per-card start failure that looks like a busy host.
