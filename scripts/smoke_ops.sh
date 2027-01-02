#!/bin/sh
# smoke_ops.sh — file operations through the bfm terminal host:
# part 1: n (mkdir) · c (copy into dir) · m (move into dir) · R (rename) · d (trash) · u (undo);
# part 2: copy conflict dialog — s (skip) · o (overwrite) · r (rename to name.2).
set -eu
B="${BIN:-./target/bloom}"
J="$HOME/.local/share/bloom/journal.tsv"
JB="$(mktemp)"
if [ -f "$J" ]; then cp "$J" "$JB"; else : > "$JB"; fi
UNDO="$HOME/.local/share/bloom/undo"
HAD_UNDO=0; [ -d "$UNDO" ] && HAD_UNDO=1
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
  printf 'q' ) | timeout 30 script -q -c "stty cols 120 rows 30; $B fm $T" /dev/null > "$OUT" 2>&1 || true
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

# Part 2: conflict dialog (s skip, o overwrite, r rename → name.2)
C="$(mktemp -d)"
mkdir "$C/sub"
echo NEW > "$C/src.txt"
echo OLD > "$C/sub/src.txt"
OUT2="$(mktemp)"
( sleep 0.6; printf '\033[B'; sleep 0.2; \
  printf 'c'; sleep 0.2; printf 'sub'; sleep 0.2; printf '\r'; sleep 0.5; printf 's'; sleep 0.5; \
  printf 'c'; sleep 0.2; printf 'sub'; sleep 0.2; printf '\r'; sleep 0.5; printf 'o'; sleep 0.5; \
  printf 'c'; sleep 0.2; printf 'sub'; sleep 0.2; printf '\r'; sleep 0.5; printf 'r'; sleep 0.5; \
  printf 'q' ) | timeout 30 script -q -c "stty cols 120 rows 30; $B fm $C" /dev/null > "$OUT2" 2>&1 || true
failc() { echo "FAIL(conflict): $1"; echo "  dir:"; ls -A "$C" | sed 's/^/    /'; echo "  sub:"; ls -A "$C/sub" | sed 's/^/    /'; rm -rf "$C" "$OUT2"; exit 1; }
TXT2="$(tr -d '\000' < "$OUT2" | sed 's/\x1b\[[0-9;]*[A-Za-z]//g')"
printf '%s\n' "$TXT2" | grep -q 'conflict:' || failc "conflict dialog prompt not shown"
printf '%s\n' "$TXT2" | grep -q 'skipped' || failc "skip (s) status missing"
test "$(cat "$C/sub/src.txt")" = "NEW" || failc "overwrite (o) did not replace sub/src.txt"
test "$(cat "$C/sub/src.txt.2")" = "NEW" || failc "rename (r) did not create sub/src.txt.2"
rm -rf "$C" "$OUT2"

# restore the user's undo journal and drop backups created by this smoke run
mkdir -p "$(dirname "$J")"
cp "$JB" "$J"
rm -f "$JB"
if [ "$HAD_UNDO" = 0 ]; then rm -rf "$UNDO"; fi
echo "SMOKE_OPS OK"
