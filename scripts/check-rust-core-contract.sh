#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

echo "==> Running sadaqa-core tests"
cargo test --manifest-path crates/core/Cargo.toml

echo "==> Checking UniFFI public API contract snapshot (contract/api.snap)"
cargo xtask api-snap --check

echo "==> Rust core contract gate PASSED"
