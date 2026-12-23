# Lesson: a script run in a container needs a mount for every local module it imports (#2332)
Topics: testing
<!-- Index: Container mounts every local import || snap-live-app lost tail_error -->

snap-live-app mounts only itself into the browser container, so a new top-level `import tail_error` (#2221) broke the service with ModuleNotFoundError. Test the container command against the script's imports (T10 in test_snap_live_app.py), not just the script on the host.
