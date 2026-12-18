# Lesson: when a later run must match an earlier one, store the exact text sent, not just its version (#1246)

Topics: workers testing

route-start records a process as "NAME vV HASH", but the file on main can change before a fix run. A version and hash say which file it was; they cannot rebuild it. So route-start also keeps the exact text (N.process.md) and later prompts replay that.

- **Lesson:** a hash proves identity, it does not give you the content back. If a later step must use the same input, save the input.
- **Lesson:** an old card with no record gets no process (fail open), so a change like this never alters cards already running.
- **Lesson:** a label is input from whoever set it. Read the last label event's actor (`issues/N/events`), and stop the start when that read fails rather than trusting the label.

Source: #1246, plan wiki/plans/label-processes.md items 3 and 4.
