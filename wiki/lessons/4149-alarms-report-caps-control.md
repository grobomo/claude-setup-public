# Lesson: an alarm reports a full disk, only a cap at each grower stops it (#4149)
Topics: deploy-and-services shell-and-scripts

Three alarm cards (#4075, #4099, RCA 0045) kept root at 93 percent visible but freed nothing. For each directory that grows, ask "where is its cap?" before adding another alarm. **Lesson:** when root-owned and user-owned parts of a fix differ, ship the user-side cap first and put the root part in one pinned, checkable script (apply, check, rollback) so the sudo run is small.
