#!/bin/sh
# smoke_ops.sh — file operations through the bfm terminal host:
# n (mkdir) · c (copy into dir) · m (move into dir) · R (rename) · d (trash) · u (undo).
set -eu
B="${BIN:-./target/bloom}"
T="$(mktemp -d)"
mkdir "$T/sub"
echo hi > "$T/alpha.txt"
echo yo > "$T/beta.txt"
echo zz > "$T/delta.txt"
OUT="$(mktemp)"
( sleep 0.6; \
  printf 'n'; sleep 0.2; printf 'box'; sleep 0.2; printf '\r'; sleep 0.4; \
  printf '\033[B'; sleep 0.2; printf '\033[B'; sleep 0.2; printf 'c'; sleep 0.2; printf 'sub'; sleep 0.2; printf '\r'; sleep 0.5; \
  printf '\033[B'; sleep 0.2; printf 'm'; sleep 0.2; printf 'sub'; sleep 0.2; printf '\r'; sleep 0.5; \
  printf 'R'; sleep 0.2; printf 'gamma.txt'; sleep 0.2; printf '\r'; sleep 0.5; \
  printf '\033[B'; sleep 0.2; printf 'd'; sleep 0.6; printf 'u'; sleep 0.6; \
  printf 'q' ) | timeout 30 script -q -c "$B fm $T" /dev/null > "$OUT" 2>&1 || true
fail() { echo "FAIL: $1"; echo "  dir:"; ls -A "$T" | sed 's/^/    /'; echo "  sub:"; ls -A "$T/sub" | sed 's/^/    /'; rm -rf "$T" "$OUT"; exit 1; }
test -d "$T/box" || fail "mkdir (n) did not create box/"
test -f "$T/sub/alpha.txt" || fail "copy (c) did not put alpha.txt into sub/"
test -f "$T/sub/beta.txt" || fail "move (m) did not move beta.txt into sub/"
test ! -f "$T/beta.txt" || fail "move left beta.txt behind"
test -f "$T/gamma.txt" || fail "rename (R) did not produce gamma.txt"
TXT="$(tr -d '\000' < "$OUT" | sed 's/\x1b\[[0-9;]*[A-Za-z]//g')"
for want in 'created box/' 'copied ' 'moved ' 'renamed ' 'trashed ' 'restored '; do
  printf '%s\n' "$TXT" | grep -q "$want" || fail "missing status: $want"
done
rm -rf "$T" "$OUT"
echo "SMOKE_OPS OK"
