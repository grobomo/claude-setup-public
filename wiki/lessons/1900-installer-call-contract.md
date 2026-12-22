# Lesson: a caller must not guess an installer's arguments (#1900)
Topics: deploy-and-services

Passing a made-up argument ("install") to many scripts breaks the ones with their own usage. Make scripts opt in with a marker that states the exact call, and test each marked one. Gotcha: stub installers in tests also need the marker.
