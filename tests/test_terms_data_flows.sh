#!/usr/bin/env bash
. "$(dirname "$0")/lib/hermetic-header.sh"
# #4477: the terms page Data flows part names
# the owner of every host the setup boxes and
# the builder roles download from, and the
# distro package mirrors for every dnf use.
# Usage: bash tests/test_terms_data_flows.sh [TERMS]
set -u
D=$(cd "$(dirname "$0")/.." && pwd)
T=${1:-$D/wiki/legal/terms-and-risks.md}
Q=$D/wiki/howto/customer-quickstart.md
N=$D/wiki/howto/set-up-new-vps.md
f=0
bad() { echo "FAIL $1"; f=1; }
# host -> owner (the words the terms page uses)
owner() {
  case $1 in
    github.com|*.github.com) echo GitHub ;;
    raw.githubusercontent.com) echo GitHub ;;
    claude.ai|*.claude.ai) echo Anthropic ;;
    *) echo "" ;;
  esac
}
# box lines: fenced or 4-space indented code
boxes() {
  awk -v s="$2" '/^## /{p=(s==""||index($0,s)==1)}
    /^```/{b=!b;next}
    p&&(b||/^    /)' "$1"
}
src=$( { boxes "$Q" ""; boxes "$N" "## 5.";
  cat "$D"/modules/vps-builder/roles/*/defaults/main.yml; } )
flows=$(awk '/^## /{p=($0=="## Data flows")} p' "$T")
[ -n "$flows" ] || bad "terms: no Data flows part"
hosts=$(echo "$src" | grep -oE 'https://[A-Za-z0-9.-]+' |
  sed 's,https://,,' | sort -u)
[ -n "$hosts" ] || bad "no download hosts found"
for h in $hosts; do
  o=$(owner "$h")
  [ -n "$o" ] || { bad "host with no owner: $h"; continue; }
  echo "$flows" | grep -q "^- $o" ||
    bad "Data flows: no line for $o ($h)"
done
# dnf in a box or a dnf task -> mirrors
n=$(echo "$src" | grep -cw dnf)
r=$(cat "$D"/modules/vps-builder/roles/*/tasks/*.yml |
  grep -c 'ansible.builtin.dnf')
if [ $((n + r)) -gt 0 ]; then
  echo "$flows" | grep -qi '^- Distro package mirrors' ||
    bad "Data flows: no package mirrors line ($n box, $r task)"
  echo "$flows" | grep -i '^Who can see it' |
    grep -qi 'mirrors' ||
    bad "Who can see it: does not name the mirrors"
fi
[ $f = 0 ] && echo "ok terms data flows"
exit $f
