# 0046: Private CA root key is made on the phone (#183)
<!-- Index: 0046: Private CA root key is made on the phone (#183) || accepted -->

Status: accepted 2026-12-12 (the user answered "a) iSH on phone" on #183).

## Context
HTTPS for the todo app uses a private CA ([plan](../plans/https-private-ca.md)). The root key can sign certs the phone trusts, within the name constraints (`.internal` names and the VPN subnet). Where should that key live?

## Options
a) Made and kept in iSH (an Alpine Linux shell app) on the phone. Once a year the user pastes in a signing request and pastes back the signed intermediate.
b) On the server, encrypted with a passphrase the user types over SSH.

## Choice
a.

## Why
- Anything typed on this server is readable by Claude's user, so with b a tricked Claude could capture the passphrase and sign with the root. With a, the root key never touches the server (same reasoning as [0045](0045-user-presses-buy.md)).
- The cost is one paste each way per year, with exact commands at phone width.

## Consequences
- The server holds only the intermediate key (pathlen 0, 1 year). If it leaks, the name constraints limit the damage and a new intermediate needs no phone change.
- Losing the phone (or iSH data) loses the root: then a new root and a new profile. The user can keep an encrypted copy of the root key off the server.
