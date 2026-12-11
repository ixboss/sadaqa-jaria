#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

echo "==> sadaqa-jaria verify-fast"
bash "$ROOT_DIR/scripts/prelaunch-gate.sh"

CHANGED_CORE="$(git status --porcelain | awk '{print $NF}' | grep -E '^(packages/|js/|tests/|apps/web-desktop/)' || true)"
if [[ -n "$CHANGED_CORE" ]] && command -v npm >/dev/null 2>&1; then
  echo "==> Running npm run test:core for changed JS/core files"
  env NPM_CONFIG_UPDATE_NOTIFIER=false npm run test:core
else
  echo "==> Skipping JS/core tests (iOS-only or no core JS changes)"
fi

echo "==> VERIFY_FAST PASSED"
