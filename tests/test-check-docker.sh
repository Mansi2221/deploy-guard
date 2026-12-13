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

echo "=== check-docker.sh ==="

# Test 1: No Dockerfile produces PASS
echo "--- No Dockerfile ---"
mkdir -p "$TMPDIR/no-docker"
(cd "$TMPDIR/no-docker" && bash "$SCRIPT_DIR/scripts/check-docker.sh" "" 2>/dev/null) || true
RESULT=$(head -1 /tmp/deploy-guard-docker.result)
assert_eq "no Dockerfile returns PASS" "PASS" "$RESULT"

# Test 2: Good Dockerfile produces PASS
echo "--- Good Dockerfile ---"
mkdir -p "$TMPDIR/good"
cat > "$TMPDIR/good/Dockerfile" <<'DOCKER'
FROM node:20-alpine
WORKDIR /app
COPY package*.json ./
RUN npm ci --only=production
COPY . .
USER node
HEALTHCHECK CMD wget -q --spider http://localhost:3000/health || exit 1
CMD ["node", "server.js"]
DOCKER
touch "$TMPDIR/good/.dockerignore"
(cd "$TMPDIR/good" && bash "$SCRIPT_DIR/scripts/check-docker.sh" "Dockerfile" 2>/dev/null) || true
RESULT=$(head -1 /tmp/deploy-guard-docker.result)
assert_eq "good Dockerfile returns PASS" "PASS" "$RESULT"

# Test 3: Dockerfile with :latest tag produces WARN
echo "--- :latest tag ---"
mkdir -p "$TMPDIR/latest"
cat > "$TMPDIR/latest/Dockerfile" <<'DOCKER'
FROM node:latest
WORKDIR /app
COPY . .
USER node
HEALTHCHECK CMD curl -f http://localhost:3000/ || exit 1
CMD ["node", "server.js"]
DOCKER
touch "$TMPDIR/latest/.dockerignore"
(cd "$TMPDIR/latest" && bash "$SCRIPT_DIR/scripts/check-docker.sh" "Dockerfile" 2>/dev/null) || true
RESULT=$(head -1 /tmp/deploy-guard-docker.result)
assert_eq ":latest tag returns WARN" "WARN" "$RESULT"

# Test 4: Dockerfile copying .env produces FAIL
echo "--- Copies .env file ---"
mkdir -p "$TMPDIR/secrets"
cat > "$TMPDIR/secrets/Dockerfile" <<'DOCKER'
FROM node:20-alpine
WORKDIR /app
COPY .env .
USER node
HEALTHCHECK CMD curl -f http://localhost:3000/ || exit 1
CMD ["node", "server.js"]
DOCKER
touch "$TMPDIR/secrets/.dockerignore"
(cd "$TMPDIR/secrets" && bash "$SCRIPT_DIR/scripts/check-docker.sh" "Dockerfile" 2>/dev/null) || true
RESULT=$(head -1 /tmp/deploy-guard-docker.result)
assert_eq "copying .env returns FAIL" "FAIL" "$RESULT"

# Test 5: Missing USER and HEALTHCHECK produces WARN
echo "--- No USER or HEALTHCHECK ---"
mkdir -p "$TMPDIR/minimal"
cat > "$TMPDIR/minimal/Dockerfile" <<'DOCKER'
FROM node:20-alpine
WORKDIR /app
COPY . .
CMD ["node", "server.js"]
DOCKER
touch "$TMPDIR/minimal/.dockerignore"
(cd "$TMPDIR/minimal" && bash "$SCRIPT_DIR/scripts/check-docker.sh" "Dockerfile" 2>/dev/null) || true
RESULT=$(head -1 /tmp/deploy-guard-docker.result)
assert_eq "no USER/HEALTHCHECK returns WARN" "WARN" "$RESULT"

echo ""
echo "Results: $PASS/$TOTAL passed, $FAIL failed"
[ "$FAIL" -eq 0 ] || exit 1
