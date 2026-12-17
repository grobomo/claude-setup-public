#!/bin/sh
# Tests block-sudo-probes.py: probes blocked (exit 2), real work allowed.
# Test commands are literal strings ($(...) must NOT expand here).
# shellcheck disable=SC2016
H=$(cd "$(dirname "$0")/.." && pwd)/block-sudo-probes.py
fail=0
run() { # $1 = expected exit, $2 = command
  j=$(python3 -I -c 'import json,sys;print(json.dumps({"tool_input":{"command":sys.argv[1]}}))' "$2")
  printf '%s' "$j" | python3 -I "$H" 2>/dev/null; rc=$?
  if [ "$rc" = "$1" ]; then echo "ok   $1 <- $2"
  else echo "FAIL want $1 got $rc <- $2"; fail=1; fi
}
run 2 'sudo -n true'
run 2 'sudo true'
run 2 'sudo /bin/true'
run 2 'sudo -v'
run 2 'sudo -l'
run 2 'sudo -nv'
run 2 'echo x; sudo -n true && echo open'
run 2 'if sudo -n true 2>/dev/null; then echo y; fi'
run 2 'x=$(sudo -n true)'
run 2 'sudo -n true >/dev/null 2>&1'
run 0 'sudo sh /path/install-thing.sh'
run 0 'sudo systemd-run --unit=x --on-active=90s /a/b.sh prereqs'
run 0 'sudo -n id -u'
run 0 'grep -n "sudo -n true" wiki/lessons.md'
run 0 'echo sudoers; ls /etc/sudoers.d'
run 0 'test -e /run/claude-sudo-window && echo open'
run 0 'sudo dnf remove podman'
NL='
'
# quoted heredoc / single quotes: text only, never run -> allowed
run 0 "cat >> f <<'EOF'${NL}- no \`sudo -n true\` here${NL}EOF${NL}echo done"
run 0 "echo 'run sudo -v to refresh'"
# unquoted heredoc expands backticks -> blocked
run 2 "cat > f <<EOF${NL}\`sudo -n true\`${NL}EOF"
# probe after a quoted heredoc -> still blocked
run 2 "cat > f <<'EOF'${NL}text${NL}EOF${NL}sudo -n true"
# false positives seen 2026-12-08 (lesson 61): sudo as data, not a command
run 0 'tools/x remind "#6" 2026-12-11 "review denials (needs sudo)"'
run 0 'ls tests | grep -i sudo'
run 0 "cat > f <<EOF${NL}# sudo plan, written \$(date)${NL}see the window (gsu)${NL}EOF"
run 0 'cat a/block-sudo-probes.py; ls tests | grep -i probe'
run 0 "cat > f <<EOF${NL}Checks after (no sudo): ls -l /var/log/audit;${NL}EOF"
# ...while real probes in those spots still count
run 2 'echo "$(sudo -n true)"'
run 2 'X=1 sudo -v'
run 2 'while sudo -n true; do sleep 1; done'
# bare sudo -u claude2: must go through tools/as-claude2 (0040)
run 2 'sudo -u claude2 id'
run 2 'sudo -n -u claude2 sh -c "ls"'
run 2 'sudo -iu claude2'
run 2 'sudo -uclaude2 id'
run 2 'sudo --user=claude2 id'
run 2 'sudo --user claude2 id'
run 2 'cd /tmp && sudo -u claude2 id'
run 2 'x=$(sudo -u claude2 id)'
run 0 'tools/as-claude2 107-t5-a id'
run 0 'sudo -u claude22 id'
run 0 'grep "sudo -u claude2" f'
run 0 'echo sudo -u claude2'
run 2 'sudo -u claude3 id'
run 2 'sudo -iu claude4'
run 2 'sudo --user=claude9 id'
run 0 'tools/as-worker claude3 262-a id'
run 0 'sudo -u claude1 id'
# user given as a shell variable (#1171)
run 2 'for w in claude2 claude3; do sudo -n -u $w id; done'
run 2 'sudo -u "$w" id'
run 2 'sudo -u ${w} id'
run 2 'sudo --user=$w id'
run 2 'sudo --user "$w" id'
run 2 'sudo -iu $w'
run 2 'sudo -u claude$n id'
run 2 'sudo -u claude${n} id'
run 2 'sudo -u c$x id'
run 0 'tools/as-worker $w step id'
run 0 'sudo -n -l -U claude'
run 0 'echo sudo -u $w'
if printf 'not json' | python3 -I "$H"; then echo "ok   bad input allowed"; else echo "FAIL bad input"; fail=1; fi
if [ $fail = 0 ]; then echo "ALL PASS"; else echo "SOME FAILED"; exit 1; fi
