# Lesson: a file built for a model needs a filter, a per-item cut and a total cap, or it grows until the call times out (#3357)
Topics: workers testing

The planner feed (#3348) listed every card and full comments: 536 kB, and the draft hit its 900 s timeout. Three cuts fixed it in `write_feed` (modules/runner/start-planner-run): only open Queued/Now cards, each comment block cut to 2000 chars with `[cut N chars]`, and a 150000-byte cap that drops the oldest comments first.

- Filter at the source: the returned card set feeds the adopt check, so one filter also limits what the model may adopt.
- Drop the oldest first and keep the newest: the newest comment is the one the run acts on.
- Print the size every tick (`feed: N bytes`) so growth shows in the log before it times out.
