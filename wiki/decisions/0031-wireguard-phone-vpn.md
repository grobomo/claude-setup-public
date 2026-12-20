# 0031: WireGuard for private phone access
<!-- Index: 0031: WireGuard for private phone access -->

Status: accepted 2026-12-08 (user, #74/#75: "Need to get wireguard set up
first"; earlier #69 option A).

## Choice
Self-hosted WireGuard: this server = 10.66.66.1, the phone = 10.66.66.2,
UDP 51820. Private pages (web app #74, private wiki #69) listen only on
10.66.66.1.

## Software review (rule 6)
- Server: `wireguard-tools` 1.0.20250521 from AlmaLinux AppStream
  (distro, signed); kernel module ships with the distro kernel;
  firewalld has a `wireguard` service file. Nothing third-party.
- Phone: the official "WireGuard" iOS app (WireGuard Development Team,
  open source; listed on wireguard.com/install; from memory, not
  re-checked today). Keys are made on the
  phone; only its PUBLIC key goes to the server.
- Exposure: one UDP port. WireGuard answers nothing to packets without
  a valid key (silent to scanners; wireguard.com/protocol).

## Undo
setup-wireguard-server.sh header (disable service, close the port).
