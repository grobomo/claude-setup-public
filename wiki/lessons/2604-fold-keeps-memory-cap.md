# Lesson: a fold that deletes a .service must carry its MemoryMax into the manifest (#2604)
Topics: deploy-and-services

Four folds (#2587, #2593, #2528, #2525) dropped `MemoryMax=` with the unit and nobody noticed until a card listed them. Check a fold's diff with `git log -S MemoryMax`, and set `memory_max` in the job manifest (decision 0200). A test that lists each fold commit and its removed value keeps it honest. Also: `git checkout FILE` after a sed mutation also discards your own uncommitted edit of that file; use tools/run-mutation.
