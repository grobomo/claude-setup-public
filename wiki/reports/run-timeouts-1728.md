<!-- Index: Run timeouts: where the 60 min went || #2130 -->
# Runs that hit the 60 min limit (#2130)

Part of #1728. Source: my own transcripts in `~/.claude/projects/` (claude2 account), read with a small script that pairs each tool call with its result. Times are seconds from call to result. Commands are cut to their start; no output is copied. Only 3 of the 18 runs ran as claude2.

## #2019 (12-22 00:53)

```
sec  command start
601  R=tools/route-cards-to-workers;
     cp $R /tmp/r.bak (mutation test)
590  F=/tmp/claude-.../tasks/...
     (poll background push output)
561  O=/tmp/claude-.../...
     (poll background push output)
```

Minutes per kind: tests 27, poll background push 25, poll remote branch 4.

## #2019 (12-22 01:56)

```
sec  command start
601  F=/tmp/claude-.../...
     (poll background push output)
598  for i in $(seq 57); do
     git ls-remote origin claude4/...
575  for i in $(seq 55); do
     git ls-remote origin claude4/...
```

Minutes per kind: tests 14, poll remote branch 43.

## #2062 (12-22 04:17)

```
sec  command start
601  until grep -q . /tmp/claude-...
     (poll background push output)
600  sed -i 's/r.prs = lambda ...'
     (mutation + test run)
586  for i in $(seq 38); do
     git ls-remote --exit-code ...
```

Minutes per kind: tests 30, poll background push 10, poll remote branch 9.

## Causes

```
cause                  runs  min
waiting on pre-push       3   39
 (poll bg output or
  ls-remote loop)
waiting on another        1   43
 worker's branch
 (claude4, ls-remote)
own test/mutation runs    3   71
 at the 10 min cap
```

Fixes (one per cause):

- Pre-push wait: once `git push` runs in the background, open the PR and end the run, and let the router note a refused push as a fix run, instead of polling up to 10 min per call.
- Another worker's branch: forbid polling a branch that belongs to another worker in the worker prompt; a card that depends on one is a blocked card, not a wait.
- Long tests: tools/run-mutation and test calls get a hard timeout below 5 min and the worker runs only the one test file for its change, never a router test file (#2097).

## Not on this account

```
#1756 claude5  #1816 claude6
#1910 claude6  #1927 claude4
#1927 claude5  #1987 claude6
#2013 claude5  #2017 claude6
#2017 claude5  #2046 claude5
#2048 claude4  #2068 claude5
#2068 claude4  #2076 claude6
#2076 claude4
```
