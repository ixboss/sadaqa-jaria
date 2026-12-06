# MAP.md — Sadaqa Jaria Repository Operating Map

Quick routing map for agents and contributors. Canonical contracts live in [ARCHITECTURE.md](ARCHITECTURE.md), [DESIGN.md](DESIGN.md), and [REA_SPEC.md](REA_SPEC.md).

## Subsystems

| Path | Ownership & Role | Status |
| :--- | :--- | :--- |
| `crates/core/` | **Headless Shared Rust Core** (Phase 1+): sync, FFI-friendly engines (`prayer`, `hijri`, `search`, `storage`), pinned `uniffi =0.33.0` sync+throws FFI (`src/ffi.rs`, `src/bin/uniffi-bindgen.rs`), `content.db` (RO) / `user.db` (RW) split, atomic `widget_snapshot.json`. | Active (Slice 1.2) |
| `crates/core/sql/` | Split SQLite DDLs: `content_schema.sql` (bundled immutable corpus + FTS5) and `user_schema.sql` (private RW state + V2.0 `salah_log`/`exemption_ranges` hooks). | Active (Slice 1.1) |
| `scripts/build-ios-xcframework.sh` | Reproducible macOS build script for `SadaqaCoreFFI.xcframework` (`aarch64-apple-ios` + `aarch64-apple-ios-sim`), Swift bindings, and embedded `PrivacyInfo.xcprivacy`. | Active (Slice 1.2) |
| `apps/ios-native/Support/PrivacyInfo.xcprivacy` | Apple Privacy Manifest (Required Reason APIs for file timestamps, boot time, disk space, UserDefaults; zero tracking/data collection). | Active (Slice 1.2) |
| `apps/ios-native/Core/V2/` | Strictly sync+throws `CoreAPI` protocol, offline `MockCoreAPI`, and `#if canImport(sadaqa_coreFFI)` `RustCoreAPI` adapter (`CoreTypes.swift`, `CoreAPI.swift`, `CoreAPI+FFI.swift`). | Active (Slice 1.3) |
| `apps/ios-native/App/V2/` | Flagship iOS 18+/26+ shell: Deep Forest Emerald / Warm Paper tokens + `DigitFormatter` (`AtharTheme.swift`) and native iOS 26 `TabView` + iOS 18 Metal fallback (`TieredTabShellView.swift`). | Active (Slice 1.3) |
| `apps/ios-native/Shaders/` | GPU-lightweight Metal `layerEffect` shader (`RefractiveGlass.metal`) for the iOS 18-25 magnifying refractive glass tab-bar lens fallback. | Active (Slice 1.3) |
| `apps/ios-native/Widgets/WidgetSnapshotReader.swift` | Pure-`Foundation` App Group (`group.app.sadaqa.shared`) `widget_snapshot.json` reader matching Rust `WidgetSnapshot` field-for-field + `Text(timerInterval:)` helper (zero SQLite/Rust/Adhan). | Active (Slice 1.3) |
| `packages/core-data/` | Legacy JS canonical reference: `schema.sql`, `engines/*.js`, vendored `adhan@4.4.6`, DB build/verify scripts. | Reference |
| `packages/design-tokens/` | Design tokens (`tokens.json`, generated CSS/Swift/Kotlin tokens). | Reference |
| `apps/web-desktop/` | Web PWA + Electron shared frontend (Golden Reference for v2). | Frozen in Slice 1.1 |
| `apps/electron/` | Electron desktop shell wrapping `apps/web-desktop`. | Frozen in Slice 1.1 |
| `apps/ios-native/` | Native iOS SwiftUI app (legacy `SadaqaApp.swift` intact while V2 shell + UniFFI adapters roll out in Slices 1.2-1.4). | Active (Slice 1.3) |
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

# Verify Swift UniFFI bindings generation on Linux (output outside repo)
cargo build -p sadaqa-core && cargo run -p sadaqa-core --bin uniffi-bindgen -- generate \
  --library target/debug/libsadaqa_core.so --language swift --out-dir /tmp/sadaqa-swift-bindings

# Build iOS XCFramework (macOS with Xcode + iOS rustup targets)
./scripts/build-ios-xcframework.sh
```

## Storage & Extension Contract

- **`content.db`** — Read-only bundled corpus (`SQLITE_OPEN_READ_ONLY` + `PRAGMA query_only = ON`).
- **`user.db`** — Private read-write WAL database (`Application Support`), sole owner: `crates/core`. Zero cross-DB `REFERENCES` to `content.db`.
- **WidgetKit / Extensions** — Zero SQLite/Rust linked in widgets. Rust writes an atomic App Group `widget_snapshot.json` (temp file + `fsync` + `rename`).
