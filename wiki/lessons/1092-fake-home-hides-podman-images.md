# Lesson: a test that fakes HOME hides rootless podman's images; set XDG_DATA_HOME and XDG_CONFIG_HOME to the real ones first (#1092)

Rootless podman finds its image store and config under `$HOME/.local/share/containers` and `$HOME/.config/containers` unless `XDG_DATA_HOME` / `XDG_CONFIG_HOME` say otherwise. The backup tests run the script with `HOME=$T/h1` (a throwaway home), so `podman image exists` answered "no" for an image that `podman images` listed a moment earlier, and the real-container checks failed with "image is not pulled". Fix in the test, not the script: before faking HOME, `export XDG_DATA_HOME=${XDG_DATA_HOME:-$HOME/.local/share}` and the same for `XDG_CONFIG_HOME`.

Check: in a test that sets HOME, run `HOME=/tmp/x podman image exists IMAGE; echo $?` next to the same command without the HOME override; different answers mean the store moved.
