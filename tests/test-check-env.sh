#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
PASS=0
FAIL=0
TOTAL=0

assert_eq() {
  TOTAL=$((TOTAL + 1))
  local desc="$1" expected="$2" actual="$3"
  if [ "$expected" = "$actual" ]; then
    PASS=$((PASS + 1))
    echo "  PASS: $desc"
  else
    FAIL=$((FAIL + 1))
    echo "  FAIL: $desc (expected '$expected', got '$actual')"
  fi
}

TMPDIR=$(mktemp -d)
trap 'rm -rf "$TMPDIR"' EXIT

echo "=== check-env.sh ==="

# Test 1: No .env.example produces PASS
echo "--- No .env.example ---"
mkdir -p "$TMPDIR/no-env"
(cd "$TMPDIR/no-env" && bash "$SCRIPT_DIR/scripts/check-env.sh" ".env.example" 2>/dev/null) || true
RESULT=$(head -1 /tmp/deploy-guard-env.result)
assert_eq "missing .env.example returns PASS" "PASS" "$RESULT"

# Test 2: All vars referenced produces PASS
echo "--- All vars referenced ---"
mkdir -p "$TMPDIR/all-ref"
cat > "$TMPDIR/all-ref/.env.example" <<'ENVFILE'
DATABASE_URL=
API_KEY=
ENVFILE
cat > "$TMPDIR/all-ref/app.js" <<'JS'
const db = process.env.DATABASE_URL;
const key = process.env.API_KEY;
JS
(cd "$TMPDIR/all-ref" && bash "$SCRIPT_DIR/scripts/check-env.sh" ".env.example" 2>/dev/null) || true
RESULT=$(head -1 /tmp/deploy-guard-env.result)
assert_eq "all vars referenced returns PASS" "PASS" "$RESULT"

# Test 3: Unreferenced var produces WARN
echo "--- Unreferenced var ---"
mkdir -p "$TMPDIR/missing-ref"
cat > "$TMPDIR/missing-ref/.env.example" <<'ENVFILE'
DATABASE_URL=
UNUSED_VAR=
ENVFILE
cat > "$TMPDIR/missing-ref/app.js" <<'JS'
const db = process.env.DATABASE_URL;
JS
(cd "$TMPDIR/missing-ref" && bash "$SCRIPT_DIR/scripts/check-env.sh" ".env.example" 2>/dev/null) || true
RESULT=$(head -1 /tmp/deploy-guard-env.result)
assert_eq "unreferenced var returns WARN" "WARN" "$RESULT"

# Test 4: Empty .env.example produces PASS
echo "--- Empty .env.example ---"
mkdir -p "$TMPDIR/empty-env"
echo "# just a comment" > "$TMPDIR/empty-env/.env.example"
(cd "$TMPDIR/empty-env" && bash "$SCRIPT_DIR/scripts/check-env.sh" ".env.example" 2>/dev/null) || true
RESULT=$(head -1 /tmp/deploy-guard-env.result)
assert_eq "empty .env.example returns PASS" "PASS" "$RESULT"

echo ""
echo "Results: $PASS/$TOTAL passed, $FAIL failed"
[ "$FAIL" -eq 0 ] || exit 1
