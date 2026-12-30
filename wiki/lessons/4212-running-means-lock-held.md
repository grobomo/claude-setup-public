# Lesson: "is it running?" must ask the same thing that defines the run (the lock), not a part of it (the child process) (#4212)
Topics: comms-app testing

Stop (#3728) asked "is the model process alive?", but a chat turn runs from CHAT_LOCK acquire to release. Every tap outside the model call got 409, and a `.catch(function(){})` hid it. Tests that tap only in the convenient window pass while the feature fails live: test each phase of the thing being cancelled, and never swallow a server's refusal in the UI. See wiki/rca/0074-chat-stop-does-nothing.md.
