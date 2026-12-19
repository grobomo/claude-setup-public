# Lesson: a podman run under systemd needs --log-driver=none, or its stderr lands in the journal as errors (#1347)

With the default journald log driver, podman copies the container's stderr into the user journal at priority err, tagged with the random container name (interesting_*). The service that started it gets the blame: 55 "errors" in run-health-checks.service were the app-pages check's sample-app server log, not failures. When the script already captures the output (redirect to a file), pass `--log-driver=none`. Source: #1347, #531.

Topics: deploy-and-services
