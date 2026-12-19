#!/usr/bin/env bash
# Tests for tools/check-workflow-images (#866): no CI workflow may
# pull an image from Docker Hub (decision 0089).
# Usage: bash tests/test_check_workflow_images.sh
# shellcheck disable=SC2016,SC2034
set -u
ROOT=$(cd "$(dirname "$0")/.." && pwd)
C=$ROOT/tools/check-workflow-images
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT INT TERM
pass=0; fail=0
check() { if eval "$2"; then echo "PASS  $1"; pass=$((pass+1)); else echo "FAIL  $1"; echo "      out: $out"; fail=$((fail+1)); fi; }
run() { out=$("$C" "$@" 2>&1); rc=$?; }
# yml N BODY: write fixture workflow wN.yml, print its path
yml() { printf '%s\n' "$2" > "$T/w$1.yml"; echo "$T/w$1.yml"; }

f=$(yml 1 'jobs:
  a:
    container: almalinux:10')
run "$f"
check "1 bare container: image is found" '[ $rc -eq 1 ] && [[ "$out" == *"w1.yml:3: almalinux:10"* ]]'

f=$(yml 2 'jobs:
  a:
    container: quay.io/almalinuxorg/almalinux:10
  b:
    container: public.ecr.aws/docker/library/debian:12
  c:
    container: ${{ matrix.image }}
  d:
    container: localhost/x:1')
run "$f"
check "2 registry hosts, expressions, localhost pass" '[ $rc -eq 0 ] && [ -z "$out" ]'

f=$(yml 3 '    strategy:
      matrix:
        include:
          - image: debian:12   # comment
          - image: "public.ecr.aws/docker/library/alpine:3.20"
        image: ["quay.io/almalinuxorg/almalinux:10", "alpine:3.20"]')
run "$f"
check "3 matrix include and flow list" '[ $rc -eq 1 ] && [[ "$out" == *":4: debian:12"* ]] && [[ "$out" == *":6: alpine:3.20"* ]] && [[ "$out" != *"3.20\""* ]] && [ "$(grep -c "w3.yml" <<<"$out")" -eq 2 ]'

f=$(yml 4 '        image:
          - quay.io/almalinuxorg/almalinux:10
          - "debian:12"
    steps:
      - run: echo')
run "$f"
check "4 block list under image:" '[ $rc -eq 1 ] && [[ "$out" == *":3: debian:12"* ]] && [ "$(grep -c "w4.yml" <<<"$out")" -eq 1 ]'

f=$(yml 5 '      - run: docker run --rm -e A=${{ matrix.x }} -v "$PWD:/w" -w /w almalinux:10.2 sh t.sh
      - run: |
          docker run --rm -v "$PWD:/w:ro" \
            alpine:3.20 sh -c "true"
      - run: podman pull docker.io/library/debian:12
      - run: docker run --rm quay.io/almalinuxorg/almalinux:10 true')
run "$f"
check "5 docker/podman run+pull, continuation, expression" '[ $rc -eq 1 ] && [[ "$out" == *":1: almalinux:10.2"* ]] && [[ "$out" == *":3: alpine:3.20"* ]] && [[ "$out" == *":5: docker.io/library/debian:12"* ]] && [ "$(grep -c "w5.yml" <<<"$out")" -eq 3 ]'

f=$(yml 6 '      - uses: docker://alpine:3.20
      - uses: docker://public.ecr.aws/docker/library/alpine:3.20
      - uses: actions/checkout@abc')
run "$f"
check "6 uses: docker:// refs" '[ $rc -eq 1 ] && [[ "$out" == *":1: alpine:3.20"* ]] && [ "$(grep -c "w6.yml" <<<"$out")" -eq 1 ]'

f=$(yml 7 '    container: index.docker.io/library/alpine:3.20')
run "$f"
check "7 explicit docker.io host is found" '[ $rc -eq 1 ]'

run "$T/nope.yml"
check "8 missing file is a usage error" '[ $rc -eq 2 ]'

mkdir "$T/dir"; cp "$T/w2.yml" "$T/dir/ok.yaml"; cp "$T/w1.yml" "$T/dir/bad.yml"; echo 'container: alpine:1' > "$T/dir/skip.txt"
run "$T/dir"
check "9 dir scan: .yml and .yaml only" '[ $rc -eq 1 ] && [[ "$out" == *"bad.yml:3"* ]] && [[ "$out" != *skip.txt* ]]'

run
check "10 this repo's workflows use no Docker Hub image" '[ $rc -eq 0 ]'

# #1369: --no-ecr also refuses public.ecr.aws (anonymous data limit).
f=$(yml 11 'jobs:
  a:
    container: public.ecr.aws/docker/library/debian:12
  b:
    container: ghcr.io/${{ github.repository_owner }}/ci-mirror/debian@sha256:1d04200c2ece1d4d75a2a6f8e11ebce7d86a2ae28b34bb2c9cbb3ee9f4953e75
  c:
    steps:
      - run: docker run --rm public.ecr.aws/docker/library/alpine:3.20 true')
run "$f"
check "11 default mode still allows ECR Public" '[ $rc -eq 0 ]'
run --no-ecr "$f"
check "12 --no-ecr finds ECR (container + run), not ghcr" '[ $rc -eq 1 ] && [[ "$out" == *":3: public.ecr.aws/docker/library/debian:12"* ]] && [[ "$out" == *":8: public.ecr.aws/docker/library/alpine:3.20"* ]] && [ "$(grep -c "w11.yml" <<<"$out")" -eq 2 ]'

# Self-activating: once the jobs are switched to the ghcr mirror (decision
# 0120, step 2), no workflow may name ECR Public any more. The signal is a
# job that uses the mirror path; the mirror workflow file alone (step 1)
# still names ECR as its copy source, and jobs may not be switched yet.
if grep -lE 'ci-mirror/' "$ROOT"/.github/workflows/*.yml 2>/dev/null | grep -qv 'mirror-ci-images.yml'; then
  run --no-ecr
  check "13 this repo's workflows pull nothing from ECR Public" '[ $rc -eq 0 ]'
else
  echo "SKIP  13 jobs not switched to the ghcr mirror yet (decision 0120)"
fi

echo "passed $pass, failed $fail"
[ "$fail" -eq 0 ]
