#!/bin/bash
# clock.sh (#1755): the harness fake clock. Source it.
# The hub (stub or real, test mode) reads HUB_CLOCK_FILE: one integer,
# seconds since the epoch (format owned by #1754). No real waiting anywhere:
# time moves only when a scenario calls clock_advance.
# shellcheck shell=bash

# clock_to_seconds 15m -> 900 (units s m h d; bare number = seconds)
clock_to_seconds() {
    local v=$1 n u
    n=${v%[smhd]}
    u=${v#"$n"}
    [[ $n =~ ^[0-9]+$ ]] || { echo "clock: bad duration '$v'" >&2; return 1; }
    case $u in
        ""|s) echo "$n" ;;
        m) echo $((n * 60)) ;;
        h) echo $((n * 3600)) ;;
        d) echo $((n * 86400)) ;;
        *) echo "clock: bad unit in '$v'" >&2; return 1 ;;
    esac
}

clock_set() {   # clock_set SECONDS (atomic: write a temp, rename)
    printf '%s\n' "$1" > "$HUB_CLOCK_FILE.tmp" && mv "$HUB_CLOCK_FILE.tmp" "$HUB_CLOCK_FILE"
}

clock_now() { cat "$HUB_CLOCK_FILE"; }

clock_advance() {   # clock_advance 15m
    local s
    s=$(clock_to_seconds "$1") || return 1
    [ "${HARNESS_FREEZE_CLOCK:-0}" = 1 ] && return 0   # mutation: time stands still
    clock_set $(( $(clock_now) + s ))
}
