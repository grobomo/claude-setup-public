# Lesson: pass `--create-password false` to `az ad sp create-for-rbac` (#1361)

Topics: security shell-and-scripts

`--create-password` defaults to true, so the call makes a password even with `--cert`. Rule: pass `--create-password false` next to `--cert`, and test that the printed steps contain it and no secret flag. Source: https://learn.microsoft.com/en-us/cli/azure/ad/sp?view=azure-cli-latest ("This is the default behavior. Set this argument to false to disable creating password credential.").
