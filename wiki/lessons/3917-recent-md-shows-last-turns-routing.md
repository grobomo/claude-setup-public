# Lesson: recent.md is written before a chat turn routes, so a test sees that turn's hand-off only on the next turn (#3917)
Topics: testing comms-app

The comms app writes the receptionist's recent.md at the start of a turn, then the turn may route the chat (watch_add). A test that routes and reads recent.md in the same turn finds the old list. Route in one turn, read after the next. The chat-handoff.log line ("hub T" or "add-local ...") tells which path ran; put it in the failure message.

To drive the hub path without a live hub: set STATE_DIR/cutover/replies to "new", HUB_SOCKET to a temp unix socket served by a small http.server handler that answers every POST with {"id": T}, and HUB_AGENT_TOKEN to a dummy value.
