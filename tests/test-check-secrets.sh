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

echo "=== check-secrets.sh ==="

# Test 1: clean directory produces PASS
echo "--- Clean directory ---"
mkdir -p "$TMPDIR/clean"
echo 'console.log("hello")' > "$TMPDIR/clean/index.js"
(cd "$TMPDIR/clean" && bash "$SCRIPT_DIR/scripts/check-secrets.sh" 2>/dev/null) || true
RESULT=$(head -1 /tmp/deploy-guard-secrets.result)
assert_eq "clean dir returns PASS" "PASS" "$RESULT"

# Test 2: AWS key detected
echo "--- AWS key ---"
mkdir -p "$TMPDIR/aws"
echo 'const key = "AKIAIOSFODNN7EXAMPLE"' > "$TMPDIR/aws/config.js"
(cd "$TMPDIR/aws" && bash "$SCRIPT_DIR/scripts/check-secrets.sh" 2>/dev/null) || true
RESULT=$(head -1 /tmp/deploy-guard-secrets.result)
assert_eq "AWS key detected as FAIL" "FAIL" "$RESULT"

# Test 3: OpenAI key detected
echo "--- OpenAI key ---"
mkdir -p "$TMPDIR/openai"
echo 'api_key = "sk-abc123def456ghi789jkl012mno"' > "$TMPDIR/openai/app.py"
(cd "$TMPDIR/openai" && bash "$SCRIPT_DIR/scripts/check-secrets.sh" 2>/dev/null) || true
RESULT=$(head -1 /tmp/deploy-guard-secrets.result)
assert_eq "OpenAI key detected as FAIL" "FAIL" "$RESULT"

# Test 4: .example files are excluded
echo "--- Example file excluded ---"
mkdir -p "$TMPDIR/example"
echo 'api_key = "sk-abc123def456ghi789jkl012mno"' > "$TMPDIR/example/config.example"
echo 'console.log("safe")' > "$TMPDIR/example/app.js"
(cd "$TMPDIR/example" && bash "$SCRIPT_DIR/scripts/check-secrets.sh" 2>/dev/null) || true
RESULT=$(head -1 /tmp/deploy-guard-secrets.result)
assert_eq "example file excluded returns PASS" "PASS" "$RESULT"

echo ""
echo "Results: $PASS/$TOTAL passed, $FAIL failed"
[ "$FAIL" -eq 0 ] || exit 1
