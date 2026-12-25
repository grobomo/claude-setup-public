#!/bin/sh
# #2964: install-leak-scan.sh refuses an OWNER with no
# claude-created repo (e.g. 'install') and writes no env
# file; an owner with repos passes. Fake gh, stub units.
set -u
R=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
D=$T/modules/monitoring
mkdir -p "$D/leak-scan" "$D/security-checks" "$T/bin" \
  "$T/h/.local/lib/claude-setup"
cp "$R/modules/monitoring/leak-scan/install-leak-scan.sh" \
  "$D/leak-scan/"
echo 'exit 0' > "$D/security-checks/install-security-checks.sh"
cat > "$T/bin/gh" <<'G'
#!/bin/sh
[ "$1" = auth ] && exit 0
[ "$3" = good-owner ] && echo repo1
exit 0
G
printf '#!/bin/sh\necho 8.30.1\n' \
  > "$T/h/.local/lib/claude-setup/gitleaks"
for c in systemctl journalctl; do
  printf '#!/bin/sh\nexit 0\n' > "$T/bin/$c"
done
chmod +x "$T/bin/"* "$T/h/.local/lib/claude-setup/gitleaks"
F=0
run() { HOME=$T/h GH_BIN=$T/bin/gh PATH=$T/bin:$PATH \
  sh "$D/leak-scan/install-leak-scan.sh" "$1" >"$T/out" 2>&1; }
E=$T/h/.config/claude-setup/leak-scan.env
if run install; then echo "FAIL: 'install' accepted"; F=1
else echo "ok: 'install' refused"; fi
if [ -e "$E" ]; then echo "FAIL: env file written"; F=1
else echo "ok: no env file"; fi
if run good-owner && grep -qx REPO_OWNER=good-owner "$E"
then echo "ok: good-owner passes"
else echo "FAIL: good-owner"; cat "$T/out"; F=1; fi
exit $F
