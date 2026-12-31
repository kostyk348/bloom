#!/bin/sh
# smoke_ops.sh — file operations through the bfm terminal host:
# n (mkdir) → ↓ d (trash) → u (undo) → verify the filesystem and the trash.
set -eu
B="${BIN:-./target/bloom}"
T="$(mktemp -d)"
echo hi > "$T/alpha.txt"
echo yo > "$T/beta.txt"
OUT="$(mktemp)"
( sleep 0.6; printf 'n'; sleep 0.2; printf 'box'; sleep 0.2; printf '\r'; sleep 0.4; \
  printf '\033[B'; sleep 0.2; printf '\033[B'; sleep 0.2; printf 'd'; sleep 0.6; \
  printf 'u'; sleep 0.6; printf 'q' ) | timeout 25 script -q -c "$B fm $T" /dev/null > "$OUT" 2>&1 || true
fail() { echo "FAIL: $1"; ls -A "$T" | sed 's/^/  dir: /'; rm -rf "$T" "$OUT"; exit 1; }
test -d "$T/box" || fail "mkdir (n) did not create box/"
test -f "$T/beta.txt" || fail "beta.txt was not restored by undo (u)"
test -f "$T/alpha.txt" || fail "alpha.txt disappeared"
TXT="$(tr -d '\000' < "$OUT" | sed 's/\x1b\[[0-9;]*[A-Za-z]//g')"
printf '%s\n' "$TXT" | grep -q 'created box/' || fail "no 'created box/' status"
printf '%s\n' "$TXT" | grep -q 'trashed ' || fail "no 'trashed' status"
printf '%s\n' "$TXT" | grep -q 'restored ' || fail "no 'restored' status"
rm -rf "$T" "$OUT"
echo "SMOKE_OPS OK"
