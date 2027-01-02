#!/bin/sh
# smoke_fm.sh — interactive smoke test for the bloom FM terminal host (bfm).
# Drives ./target/bloom fm <dir> through a pty: p (preview on), Space (mark), ↓, /bl (filter),
# Esc (clear), q (quit).
set -eu
B="${BIN:-./target/bloom}"
DIR="${1:-.}"
OUT="$(mktemp)"
( sleep 0.6; printf 'p'; sleep 0.3; printf ' '; sleep 0.3; printf '\033[B'; sleep 0.3; \
  printf '/'; sleep 0.2; printf 'bl'; sleep 0.3; printf '\033'; sleep 0.3; printf 'q' ) \
  | timeout 20 script -q -c "$B fm $DIR" /dev/null > "$OUT" 2>&1 || true
TXT="$(tr -d '\000' < "$OUT" | sed 's/\x1b\[[0-9;]*[A-Za-z]//g')"
fail() { echo "FAIL: $1"; echo "--- tail:"; printf '%s\n' "$TXT" | tail -8; rm -f "$OUT"; exit 1; }
printf '%s\n' "$TXT" | grep -q 'bloom fm  ' || fail "no header line"
printf '%s\n' "$TXT" | grep -q 'find:bl' || fail "filter text 'bl' not shown in the header"
printf '%s\n' "$TXT" | grep -q 'entries · selected:' || fail "no status line"
printf '%s\n' "$TXT" | grep -q '\.blood' || fail "no *.blood rows listed"
printf '%s\n' "$TXT" | grep -q 'type to filter' || fail "filter hint line missing"
printf '%s\n' "$TXT" | grep -q 'marked:1' || fail "mark counter marked:1 not shown after Space"
printf '%s\n' "$TXT" | grep -q 'PREVIEW ' || fail "preview panel header not shown after p"
rm -f "$OUT"
echo "SMOKE_FM OK"
