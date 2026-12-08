# comms-app

Phone todo list for the comms repo's GitHub issues (#74, plan
wiki/plans/comms-web-app.md). Open issues, most important first; a red
dot = waiting for you. Tap = newest 5 comments, answer buttons, text
box; answers go straight to GitHub (via `gh`) as you.

Reachable only over WireGuard (modules/network/wireguard): it listens
on 10.66.66.1:8080 only, and refuses to listen on all addresses.

## First-time steps

    printf 'COMMS_REPO=OWNER/REPO\n' > ~/.config/claude-setup/comms-app.env
    cp comms-app.service ~/.config/systemd/user/
    systemctl --user enable --now comms-app

Phone (WireGuard on): http://10.66.66.1:8080/

Buttons: Claude ends a question comment with a hidden marker, e.g.
`<!-- ask: yes|no -->` or `<!-- ask: a) keep|b) hide -->`.

Tests: `tests/test_serve_comms_app.sh` (fake gh, 127.0.0.1; CI).
