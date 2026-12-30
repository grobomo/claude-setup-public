# 0061: test_deploy_main.sh red on a host whose only gh is in the real ~/.local/bin
<!-- Index: RCA 0061: deploy-main test needs gh on the pinned PATH (host-dependent, red here, green in CI) || 3 checks failed under run-local-tests (#4146, part of #1728) -->

Found: 2026-12-29, card #4146. Part of #1728.

## Symptom
Under a temp HOME, 3 checks fail: "installer changed: unit gets the new path", "shim dir first on PATH: not in the unit", "1249: re-render: no unbound variable, rc 0, no temp dir left". By hand with the real HOME: 0 FAIL. CI is green. Reviews of deploy-main PRs showed a false FAIL (PR 3718).

## Cause chain
1. deploy-main renders installers with PATH=$HOME/.local/bin:/usr/local/bin:/usr/bin:/bin (tools/deploy-main lines 189, 384).
2. install-sudo-audit-github-record.sh does `GH=$(command -v gh) || exit 1`, so no gh on that PATH means no unit is rendered.
3. run-local-tests gives each suite a temp HOME (#776), so the host's gh in the real ~/.local/bin is not on the PATH. CI has gh in /usr/bin; this host has none there.
4. The test never supplied its own gh, so it silently depended on the host.

## Proof
`HOME=$(mktemp -d) bash tests/test_deploy_main.sh` -> the 3 FAILs above (before the fix), 0 FAIL after. `command -v gh` on this host is only ~/.local/bin/gh (a shim).

## Fix
The test sets its own HOME under its temp dir with a stub gh in .local/bin. Mutant: remove the stub line; the 3 checks fail on a host with no system gh (tools/run-mutation, in the PR).

## Why nothing caught it
CI hosts have /usr/bin/gh, and by-hand runs use the real HOME; only run-local-tests on a gh-less host hit it.
