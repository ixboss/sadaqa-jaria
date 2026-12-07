# MAP.md — Sadaqa Jaria Repository Operating Map

Quick routing map for agents and contributors. Canonical contracts live in [ARCHITECTURE.md](ARCHITECTURE.md), [DESIGN.md](DESIGN.md), and [REA_SPEC.md](REA_SPEC.md).

## Subsystems

| Path | Ownership & Role | Status |
| :--- | :--- | :--- |
| `crates/core/` | **Headless Shared Rust Core** (Phase 1+): sync, FFI-friendly engines (`prayer`, `hijri`, `search`, `storage`), pinned `uniffi =0.33.0` sync+throws FFI (`src/ffi.rs`, `src/bin/uniffi-bindgen.rs`), `content.db` (RO) / `user.db` (RW) split, atomic `widget_snapshot.json`. | Active (Slice 1.2) |
| `crates/core/sql/` | Split SQLite DDLs: `content_schema.sql` (bundled immutable corpus + FTS5) and `user_schema.sql` (private RW state + V2.0 `salah_log`/`exemption_ranges` hooks). | Active (Slice 1.1) |
| `scripts/build-ios-xcframework.sh` | Reproducible macOS build script for universal `SadaqaCoreFFI.xcframework` (`aarch64-apple-ios` device + `lipo`-combined `aarch64-apple-ios-sim`/`x86_64-apple-ios` simulator), copies `sadaqa_core.swift` to `Core/V2/Generated/`, and embeds `PrivacyInfo.xcprivacy`. | Active (Slice 1.4) |
| `scripts/enable-ios-rust-link.mjs` | Idempotent `apps/ios-native/project.yml` toggle (`--disable` to revert) for optional `Frameworks/SadaqaCoreFFI.xcframework` + `Core/V2/Generated/` so `xcodegen generate` works before and after building the XCFramework. | Active (Slice 1.4) |
| `packages/core-data/tools/build-content-db.mjs` | Immutable read-only `content.db` builder strictly from `crates/core/sql/content_schema.sql` + `packages/core-data/seed/*.json`: 7 canonical Hisnul Muslim `athkar_groups`, FTS5 indexes, zero user tables, `PRAGMA journal_mode=DELETE; VACUUM;`, `meta.sha256`. | Active (Slice 1.4) |
| `apps/ios-native/Tests/RustCoreIntegrationTests.swift` | Live Swift -> UniFFI -> Rust -> SQLite integration test suite (guarded by `#if canImport(sadaqa_coreFFI)` with `XCTSkip` fallback when XCFramework is not linked yet). | Active (Slice 1.4) |
| `apps/ios-native/Support/PrivacyInfo.xcprivacy` | Apple Privacy Manifest (Required Reason APIs for file timestamps, boot time, disk space, UserDefaults; zero tracking/data collection). | Active (Slice 1.2) |
| `apps/ios-native/Core/V2/` | Strictly sync+throws `CoreAPI` protocol, offline `MockCoreAPI`, `#if canImport(sadaqa_coreFFI)` `RustCoreAPI` adapter (`CoreTypes.swift`, `CoreAPI.swift`, `CoreAPI+FFI.swift`), Slice 1.5a offline city/IANA-TZ catalog, Onboarding & Gravity-Responsive Bento Today (`V2OfflineCityCatalog.swift`, `V2OnboardingStore.swift`, `V2OnboardingView.swift`, `V2TodayViewModel.swift`, `V2TodayBentoView.swift`), Slice 1.6 <=58-slot Adhan alert planner, Time Sensitive scheduler, opt-in iOS 26 Fajr AlarmKit adapter, and Reliability Center (`V2AdhanAlertPlanner.swift`, `V2AdhanNotificationService.swift`, `V2FajrAlarmKitAdapter.swift`, `V2ReliabilityCenterView.swift`), Slice 1.7 + Wave 2.0b Flagship 15-line 604-page Madina Mushaf (`V2QPC1FontCache.swift`, `V2MushafViewModel.swift`, `V2MushafPageCanvas.swift`, `V2MushafPagerView.swift`, `V2MushafScrubberView.swift`, `V2MushafHubView.swift`, `V2MushafSpineNavigator.swift`, `V2MushafTafsirAndShareView.swift`), Slice 1.8a + Wave 2.0c Athkar Hub/Reader, Haptic Tasbih, Custom Personal Duas & 99 Asma Al-Husna (`V2AthkarViewModel.swift`, `V2AthkarHubView.swift`, `V2AthkarReaderView.swift`, `V2TasbihStore.swift`, `V2HapticTasbihView.swift`, `V2PersonalDuasAndAsmaView.swift`), plus Slice 1.8b Offline Tools, Enriched Global FTS5 Search & Segmented Favorites (`V2ToolsEngines.swift`, `V2QiblaAndHijriView.swift`, `V2ZakatKhatmahAndBackupView.swift`, `V2ToolsHubAndSearchView.swift`), P1-3 Settings (`V2SettingsView.swift`), and Wave 2.0a live Arabic-first localization (`V2L10n.swift`). | Active (Wave 2.0c) |
| `apps/ios-native/Tests/V2Wave21PolishTests.swift` | Contract XCTest suite for Wave 2.1a & 2.1b: RTL Mushaf scrubber math & 40pt Fine Mode (1p/8pt), post-Isha `"فجر الغد"` guard & `activePrayerIndex == nil`, 114-Surah Search hits & `\u{06DD}` rosette formatting, `.systemLarge` + `.widgetAccentable()` + `UthmanicHafs1Ver18.ttf` in `PrayerWidgets`, and static zero-DB/zero-Adhan/zero-ActivityKit import guard. | Active (Wave 2.1b) |
| `apps/ios-native/Tests/V2Wave20AthkarWidgetTests.swift` | Contract XCTest suite for Wave 2.0c: complete offline 99 Asma Al-Husna catalog & search, Personal Duas UserDefaults/JSON CRUD persistence, 50ms anti-pocket debounce + active-app guard & progressional `.sensoryFeedback` ramp, backward-compatible `WidgetSnapshotPayload` decoding with Maghrib-shifted `islamicDayName`, and static zero-DB/zero-Adhan/zero-ActivityKit import guard. | Active (Wave 2.0c) |
| `apps/ios-native/Tests/V2Wave20MushafTests.swift` | Contract XCTest suite for Wave 2.0b: canonical 114-Surah catalog & 30-Juz start page mapping, Spine Navigator fraction-to-index clamping & instant jump, zero-vertical-scroll 15-line vs Reflow mode contract, ornamental `\u{06DD}` ayah marker formatting, and `UIAppFonts` bundled font registration in `project.yml`. | Active (Wave 2.0b) |
| `apps/ios-native/Tests/V2Wave20TodayTests.swift` | Contract XCTest suite for Wave 2.0a: Arabic-first `V2L10n` default & live AR/EN switching, Gravity Bento `.critical` (<=30m) vs `.restful` (>30m) priority + 90s grace guard, locked RTL TabView order (Today right, Search left), Daily Inspiration 3-tab cycling & Ramadan countdown, and Search 300ms debounce/chips/FTS5 sanitization. | Active (Wave 2.0a) |
| `apps/ios-native/Resources/Sounds/` | 3 bundled offline <=29s PCM `.caf` Adhan notification clips (`makkah_adhan.caf`, `madinah_adhan.caf`, `aqsa_adhan.caf`) registered as main-bundle resources for `UNNotificationSound` and `AlarmKit`. | Active (Slice 1.6) |
| `apps/ios-native/Tests/V2Slice19CutoverTests.swift` | Contract XCTest suite for Slice 1.9: RO Bundle `content.db` vs private R/W `Application Support/Athar/user.db` path separation, `V2AppRootController` onboarding->shell state machine & foreground sync, iOS 26 Light/Dark/Tinted `AppIcon.appiconset` 1024x1024 PNG validation, and V1.0 Staged Release Train guards. | Active (Slice 1.9) |
| `apps/ios-native/Tests/V2Slice18ToolsTests.swift` | Contract XCTest suite for Slice 1.8b: Zakat 85g gold / 595g silver nisab & 2.5% math, Khatmah 604-page daily/per-prayer division, Hijri ±2 clamp & Maghrib rollover, `.sadaqa` v1 export/restore round-trip + malformed/XSS rejection + transactional rollback, Qibla bearing/heading delta normalization, and FTS5 search query routing. | Active (Slice 1.8b) |
| `apps/ios-native/Tests/V2Slice18AthkarTests.swift` | Contract XCTest suite for Slice 1.8a: 7 canonical Hisnul Muslim groups non-empty & ordered, Morning/Evening/Sleep/After-Prayer/Ruqyah loading + night-window awareness, dhikr tap countdown + auto-advance + reset + persistence + favorites, Haptic Tasbih 33/66/99/100 milestones + persistence, and 123/Arabic-Indic digit formatting. | Active (Slice 1.8a) |
| `apps/ios-native/Tests/V2Slice17MushafTests.swift` | Contract XCTest suite for Slice 1.7: lazy `CGDataProvider -> CGFont -> CTFont` LRU <=6 eviction order, +/-2 prefetch bounds (1, 302, 604), RTL swipe direction + Wird sync, Clean Mode/Reflow/Hifz/bookmarks, offline Tafsir Al-Muyassar + EN translation, and Share Card zero-PUA Unicode invariant. | Active (Slice 1.7) |
| `apps/ios-native/Tests/V2Slice16AlertsTests.swift` | Contract XCTest suite for Slice 1.6: <=58-slot nearest-first cap across 15-day schedules, `athar.prayer.*` atomic replace isolation, 3 offline CAF clips + <=29s invariant, opt-in iOS 26 Fajr AlarmKit + automatic iOS 18-25/denied/error fallback, and Reliability Center diagnostics. | Active (Slice 1.6) |
| `apps/ios-native/Tests/V2Slice15TodayTests.swift` | Contract XCTest suite for Slice 1.5a: offline city nearest-match/search, 3-step onboarding state machine, Bento Edit Mode locked anchor invariant, auto-expiring 4-state Salah check-in, and atomic `widget_snapshot.json` publisher. | Active (Slice 1.5a) |
| `apps/ios-native/App/V2/` | Flagship iOS 18+/26+ shell: Deep Forest Emerald / Warm Paper tokens + `DigitFormatter` (`AtharTheme.swift`), live RustCore/Mock bootstrap + FadeThrough root + V1.0 Release Train guards (`V2AppRootView.swift`), and native iOS 26 `TabView` + iOS 18 Metal fallback wired to Today, Mushaf, Athkar, Tools, and Global FTS5 Search (`TieredTabShellView.swift`). | Active (Slice 1.9) |
| `apps/ios-native/Resources/Assets.xcassets/` | Native iOS 26 Light / Dark / Tinted 1024x1024 `AppIcon.appiconset` in AtharTheme tokens wired via `ASSETCATALOG_COMPILER_APPICON_NAME: AppIcon`. | Active (Slice 1.9) |
| `apps/ios-native/Shaders/` | GPU-lightweight Metal `layerEffect` shader (`RefractiveGlass.metal`) for the iOS 18-25 magnifying refractive glass tab-bar lens fallback. | Active (Slice 1.3) |
| `apps/ios-native/Widgets/WidgetSnapshotReader.swift` | Pure-`Foundation` App Group (`group.app.sadaqa.shared`) `widget_snapshot.json` reader matching Rust `WidgetSnapshot` field-for-field + `Text(timerInterval:)` helper (zero SQLite/Rust/Adhan). | Active (Slice 1.5b) |
| `apps/ios-native/Widgets/V2/V2PrayerWidgets.swift` | Zero-dependency 3-density Home Screen (`.systemSmall`, `.systemMedium`, `.systemLarge`) & Lock Screen (`.accessoryRectangular`, `.accessoryCircular`, `.accessoryInline`) WidgetKit extension with `UthmanicHafs` weekday calligraphy, `.widgetAccentable()`, and post-Isha `"فجر الغد"` guard via `V2WidgetTimelineBuilder.swift` (zero SQLite/GRDB/Adhan/Rust/ActivityKit). | Active (Wave 2.1b) |
| `apps/ios-native/Tests/V2Slice15WidgetTests.swift` | Contract XCTest suite for Slice 1.5b: timeline boundary transitions, non-inverted `Text(timerInterval:)` bounds, missing/stale snapshot fallbacks, `123`/`١٢٣` propagation, and static zero-DB/zero-Adhan import guard. | Active (Slice 1.5b) |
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

# Build universal iOS XCFramework (macOS with Xcode + iOS arm64/sim-arm64/sim-x86_64 targets)
./scripts/build-ios-xcframework.sh
node scripts/enable-ios-rust-link.mjs && (cd apps/ios-native && xcodegen generate)

# Build immutable RO content.db and run schema/FTS5 tests
node --test packages/core-data/tests/content-db-schema.test.mjs
node packages/core-data/tools/build-content-db.mjs
```

## Storage & Extension Contract

- **`content.db`** — Read-only bundled corpus (`SQLITE_OPEN_READ_ONLY` + `PRAGMA query_only = ON`).
- **`user.db`** — Private read-write WAL database (`Application Support`), sole owner: `crates/core`. Zero cross-DB `REFERENCES` to `content.db`.
- **WidgetKit / Extensions** — Zero SQLite/Rust linked in widgets. Rust writes an atomic App Group `widget_snapshot.json` (temp file + `fsync` + `rename`).
