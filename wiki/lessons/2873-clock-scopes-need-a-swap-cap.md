# Lesson: a MemoryMax cap alone lets a job spill into swap, so cap swap too (#2873)
Topics: clock memory
<!-- Index: Clock scopes need MemorySwapMax too || extends decision 0200 -->

MemoryMax only limits RAM; a capped job can still push swap without bound. Clock scopes now add `-p MemorySwapMax=100M`, like the house scopes in serve-comms-app.py. Extends decision 0200 (#2604). Jobs without memory_max stay unwrapped. The root clock must pick up the new jobs.py to apply it.
