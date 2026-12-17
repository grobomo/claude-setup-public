# Lesson: plant test fakes before the server starts, and add a control (#1185)

A server under test copies its environment when it starts, so a fake `gh` put on PATH later never reaches it. Plant fakes before the start, then add a control run that removes the isolation and shows the fake is seen. Without the control, a "quiet" result proves nothing.
