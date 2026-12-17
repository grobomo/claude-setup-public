# Lesson: /proc/net/dev counters restart at boot, so keep the last reading and add differences (#1103)

- A month total cannot be read from `/proc/net/dev`: the counters start at 0 on every reboot. Store the last reading; add `now - last`, and when `now < last` (reboot) add `now`.
- Count in + out and skip `lo`: the provider's quota counts both directions, loopback is not traffic.
- Test with a fake counter file (`PROC_NET_DEV`), including a reboot step, a month change and a value just under the limit.
