# Lesson: MemoryMax alone lets a unit swap instead of dying; add MemorySwapMax=0 (#2872)
Topics: testing
<!-- Index: MemoryMax needs MemorySwapMax=0 || oom probe -->
The 64M claude -p probe peaked at 64M but used 87M of swap, so no oom-kill. systemd's MemoryMax caps RAM only; MemorySwapMax=0 caps swap. Changing the pinned script also changes its sha256, so the queue step text was reworded (#1323).

Check: the test greps -p MemorySwapMax=0 in every systemd-run argv; removing it from run() fails it.
