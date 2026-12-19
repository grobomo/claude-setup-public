# Lesson: a prompt that names a command must be tested against the real command line (#1330)
Topics: workers testing

The live desk prompt tells the desk to restage the gsu plan. The real restage is `tools/approval-queue queue-ask` (it calls `stage_plan`); no tool called "restage" exists. The desk calls a thin wrapper, `tools/desk-quickfix restage-gsu`, whose command can be replaced by env, so a stub run proves the call with no gsu and no sudo.

Check: `bash tests/test_live_desk_prompt.sh` checks the prompt names the command the wrapper runs, and approval-queue still has queue-ask.
