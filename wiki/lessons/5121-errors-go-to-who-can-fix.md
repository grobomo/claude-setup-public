# Lesson: send an error to whoever can fix it; a server refusal of an agent's line is for the agent, not the user (#5121)
Topics: comms-app

The receptionist's EDIT lines were refused with a reason, and the reason was shown to the user, who could do nothing with it. Before choosing where an error message goes, ask who can act on it. Here only the agent can (resend the line), so the server reruns it once in the same turn and logs the raw line instead. Keep the retry logic a pure function with act/retry callbacks (modules/comms-app/refusal_retry.py): it tests with a fake receptionist, no server needed.
