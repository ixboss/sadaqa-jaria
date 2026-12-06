# MAP.md — Sadaqa Jaria Repository Operating Map

Quick routing map for agents and contributors. Canonical contracts live in [ARCHITECTURE.md](ARCHITECTURE.md), [DESIGN.md](DESIGN.md), and [REA_SPEC.md](REA_SPEC.md).

## Subsystems

| Path | Ownership & Role | Status |
| :--- | :--- | :--- |
| `crates/core/` | **Headless Shared Rust Core** (Phase 1+): sync, FFI-friendly engines (`prayer`, `hijri`, `search`, `storage`), `content.db` (RO) / `user.db` (RW) split, atomic `widget_snapshot.json`. | Active (Slice 1.1) |
| `crates/core/sql/` | Split SQLite DDLs: `content_schema.sql` (bundled immutable corpus + FTS5) and `user_schema.sql` (private RW state + V2.0 `salah_log`/`exemption_ranges` hooks). | Active (Slice 1.1) |
| `packages/core-data/` | Legacy JS canonical reference: `schema.sql`, `engines/*.js`, vendored `adhan@4.4.6`, DB build/verify scripts. | Reference |
| `packages/design-tokens/` | Design tokens (`tokens.json`, generated CSS/Swift/Kotlin tokens). | Reference |
| `apps/web-desktop/` | Web PWA + Electron shared frontend (Golden Reference for v2). | Frozen in Slice 1.1 |
| `apps/electron/` | Electron desktop shell wrapping `apps/web-desktop`. | Frozen in Slice 1.1 |
| `apps/ios-native/` | Native iOS SwiftUI app (consumes `crates/core` via UniFFI in Slice 1.2+). | Frozen in Slice 1.1 |
| `apps/android-native/` | Native Android Compose app. | Frozen in Slice 1.1 |
| `index.html`, `js/`, `css/`, `sw.js` | Legacy v1 static PWA (do not touch during Phase 1 core work). | Frozen |
| `tests/parity/fixtures/` | Cross-platform golden parity fixtures (prayer schedules, Qibla bearings). | Shared |

## Phase 1 Commands

```bash
# Run full Rust workspace test suite (includes 50x365 = 18,250 prayer golden vectors)
cargo test --workspace

# Strict lint gate (zero warnings)
cargo clippy --workspace --all-targets -- -D warnings

# Format check
cargo fmt --all -- --check
```

## Storage & Extension Contract

- **`content.db`** — Read-only bundled corpus (`SQLITE_OPEN_READ_ONLY` + `PRAGMA query_only = ON`).
- **`user.db`** — Private read-write WAL database (`Application Support`), sole owner: `crates/core`. Zero cross-DB `REFERENCES` to `content.db`.
- **WidgetKit / Extensions** — Zero SQLite/Rust linked in widgets. Rust writes an atomic App Group `widget_snapshot.json` (temp file + `fsync` + `rename`).
