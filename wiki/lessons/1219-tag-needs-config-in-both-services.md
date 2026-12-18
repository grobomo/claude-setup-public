# Lesson: a setting read by two services must reach both (#1219)

The router config `DEPLOY_WORKER` is router env, but the todo app is another service with its own env. The app reads the heartbeat key `deploy_worker` first, then its own env. When the router A1 card lands it should write that heartbeat key, so there is one source of truth.
