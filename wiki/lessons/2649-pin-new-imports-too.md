# Lesson: when a pinned file gains an import, pin the imported file in every steps file too (#2649)
Topics: deploy-and-services testing

Card #2649 made modules/cutover/cutover.py import modules/hub/client_env.py (the account token). wiki/queue/2148.steps pins cutover.py into /opt; its test runs the pinned files alone, so the new import failed there ("cutover get board runs") until client_env.py got its own gsu-file line.

How to apply: after adding an import to a module, grep wiki/queue/*.steps for that module. Each steps file that pins it needs the new file pinned too, and the module's hash updated (tests/test_steps_pins_current.sh names the drift).

Same card: a client that reads the account token breaks every test that starts a test-mode hub without one. Export HUB_AGENT_TOKEN in the test setup (tests/harness/run-scenario does it for all scenarios).
