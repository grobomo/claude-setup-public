# Lesson: compare what two cards plan to edit, not every path they mention (#2446)
Topics: board

A card body names files for context ("reads tools/approval-queue output") as well as files it will change. The twin check in tools/board matched on any shared path, so #2444 was refused as a twin of #2227 with no planned file in common. When both cards have a Files line, the Files lines are the contract; fall back to all text paths only when one side has none.
