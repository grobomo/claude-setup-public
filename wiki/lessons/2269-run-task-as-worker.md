# Lesson: sudo strips the env, so pass it as arguments and keep secrets out (#2270)
Topics: runner

When a run starts through sudo (`tools/as-worker`), the env is gone: pass what the run needs as `env K=V` arguments, and leave the hub socket out so the worker cannot call the hub. Test it with a fake as-worker that does `env -i`, the same stripping sudo does, then check the fake claude's env. Gotcha: `prlimit --as` limits address space, not RAM; node may need a higher value than the scope's MemoryMax.
