# Lesson: a new step that talks to the same API imports the channel's helpers, so auth hints and secret checks stay in one place (#2828)
Topics: deadman testing

github-beat imports `channels.read_secret` and `channels.http` instead of copying them. The 401/403 "check the token" hint from #2822 then reaches the new step for free, and a test with a fake API (a tiny `http.server` on port 0, the port written to a file) proves it without a network.
