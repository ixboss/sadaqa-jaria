use rusqlite::Connection;
use sadaqa_core::ffi::{
    FfiBookmarkRecord, FfiCalculationMethod, FfiHighLatitudeRule, FfiMadhab, FfiPrayerConfig,
    FfiPrayerName, FfiSalahLogEntry, FfiSalahName, FfiSalahStatus, FfiUserProgress,
    FfiWidgetPrayerItem, FfiWidgetSnapshot, SadaqaCore,
};
use sadaqa_core::{CONTENT_SCHEMA_SQL, normalize_arabic_strict, read_widget_snapshot_json};
use std::path::Path;
use tempfile::TempDir;

fn seed_content_db(path: &Path) {
    let conn = Connection::open(path).expect("create content.db");
    conn.execute_batch(CONTENT_SCHEMA_SQL).expect("apply schema");
    conn.execute(
        "INSERT INTO surahs (number, name_ar, name_en, name_translit, revelation_type, ayah_count, start_page, bismillah_rendered)
         VALUES (1, 'الفاتحة', 'Al-Fatihah', 'Al-Fatihah', 'makkah', 7, 1, 0)",
        [],
    )
    .unwrap();
    conn.execute(
        "INSERT INTO mushaf_pages (page_number, line_count, juz_start, hizb_start, surah_start)
         VALUES (1, 15, 1, 1, 1)",
        [],
    )
    .unwrap();
    conn.execute(
        "INSERT INTO ayahs (ayah_number, surah, number_in_surah, page, juz, hizb_quarter, text_uthmani, text_imlaei)
         VALUES (1, 1, 1, 1, 1, 1, 'بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ', 'بسم الله الرحمن الرحيم')",
        [],
    )
    .unwrap();
    conn.execute(
        "INSERT INTO fts_ayahs (rowid, text_norm) VALUES (1, ?1)",
        [normalize_arabic_strict("بسم الله الرحمن الرحيم")],
    )
    .unwrap();
    conn.execute(
        "INSERT INTO athkar_categories (category_id, group_id, name_ar, name_en, sort_order, solar_window)
         VALUES ('morning', 'daily', 'أذكار الصباح', 'Morning Adhkar', 1, 'fajr')",
        [],
    )
    .unwrap();
    conn.execute(
        "INSERT INTO athkar_items (rowid, item_id, category_id, sort_order, text_ar, count_target)
         VALUES (1, 'dhikr-1', 'morning', 1, 'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ', 100)",
        [],
    )
    .unwrap();
    conn.execute(
        "INSERT INTO fts_athkar (rowid, text_norm) VALUES (1, ?1)",
        [normalize_arabic_strict("سُبْحَانَ اللَّهِ وَبِحَمْدِهِ")],
    )
    .unwrap();
    conn.execute(
        "INSERT INTO cities (city_id, name_ar, name_en, country_ar, country_en, lat, lng, timezone, is_preseed)
         VALUES (1, 'مكة المكرمة', 'Makkah', 'السعودية', 'Saudi Arabia', 21.4225, 39.8262, 'Asia/Riyadh', 1)",
        [],
    )
    .unwrap();
    conn.execute(
        "INSERT INTO fts_cities (rowid, name_norm, country_norm) VALUES (1, ?1, ?2)",
        [
            normalize_arabic_strict("مكة المكرمة Makkah"),
            normalize_arabic_strict("السعودية Saudi Arabia"),
        ],
    )
    .unwrap();
}

#[test]
fn ffi_sadaqa_core_sync_roundtrip() {
    let dir = TempDir::new().unwrap();
    let content_path = dir.path().join("content.db");
    let user_path = dir.path().join("user.db");
    seed_content_db(&content_path);

    let core = SadaqaCore::open(
        content_path.to_string_lossy().into_owned(),
        user_path.to_string_lossy().into_owned(),
    )
    .expect("open SadaqaCore");

    // 1. Prayer times
    let times = core
        .compute_prayer_times(
            2026,
            3,
            20,
            FfiPrayerConfig {
                lat: 21.4225,
                lng: 39.8262,
                method: FfiCalculationMethod::UmmAlQura,
                madhab: FfiMadhab::Shafi,
                high_latitude_rule: FfiHighLatitudeRule::MiddleOfTheNight,
                fajr_offset_min: 0,
                sunrise_offset_min: 0,
                dhuhr_offset_min: 0,
                asr_offset_min: 0,
                maghrib_offset_min: 0,
                isha_offset_min: 0,
            },
        )
        .unwrap();
    assert!(times.fajr < times.sunrise && times.sunrise < times.dhuhr);
    assert!(times.dhuhr < times.asr && times.asr < times.maghrib && times.maghrib < times.isha);

    // 2. Qibla (London -> Makkah ~118.99 deg)
    let qibla = core.compute_qibla(51.5074, -0.1278).unwrap();
    assert!((qibla.bearing_degrees - 118.987219).abs() < 1e-3);
    assert!((qibla.distance_km - 4793.78).abs() < 1.0);

    // 3. Hijri
    let hijri = core.convert_to_hijri(2023, 7, 19, 0).unwrap();
    assert_eq!(hijri.year, 1445);
    assert_eq!(hijri.month, 1);
    assert_eq!(hijri.day, 1);
    assert_eq!(hijri.month_name_ar, "محرم");

    // 4. FTS5 search (ayahs, athkar, cities)
    assert_eq!(core.search_ayahs("الرحمن".into(), 10).unwrap().len(), 1);
    assert_eq!(core.search_athkar("سبحان".into(), 10).unwrap().len(), 1);
    assert_eq!(core.search_cities("Makkah".into(), 10).unwrap().len(), 1);

    // 5. Reading progress & bookmarks
    let prog = FfiUserProgress {
        uuid: "prog-1".into(),
        page: 1,
        line_number: 5,
        surah: Some(1),
        ayah_number: Some(1),
        updated_at: 1_774_000_000_000,
    };
    core.save_reading_progress(prog.clone()).unwrap();
    assert_eq!(core.get_reading_progress().unwrap(), Some(prog));

    let bm = FfiBookmarkRecord {
        uuid: "bm-1".into(),
        page: 1,
        line_number: Some(2),
        ayah_number: Some(1),
        label_ar: Some("الفاتحة".into()),
        created_at: 1_774_000_000_000,
        updated_at: 1_774_000_000_000,
        deleted: false,
    };
    core.upsert_bookmark(bm.clone()).unwrap();
    assert_eq!(core.list_bookmarks().unwrap(), vec![bm]);

    // 6. V2.0 salah_log
    let entry = FfiSalahLogEntry {
        uuid: "salah-1".into(),
        day_key: "2026-03-20".into(),
        prayer_name: FfiSalahName::Fajr,
        status: FfiSalahStatus::Prayed,
        logged_at: 1_774_000_000_000,
        updated_at: 1_774_000_000_000,
        deleted: false,
    };
    core.log_salah_state(entry.clone()).unwrap();
    assert_eq!(
        core.get_salah_log_for_day("2026-03-20".into()).unwrap(),
        vec![entry]
    );

    // 7. Atomic widget_snapshot.json
    let snap_path = dir.path().join("widget_snapshot.json");
    core.write_widget_snapshot_atomic(
        snap_path.to_string_lossy().into_owned(),
        FfiWidgetSnapshot {
            schema_version: 1,
            generated_at_ms: 1_774_000_000_000,
            city_name: "Makkah".into(),
            timezone: "Asia/Riyadh".into(),
            hijri_date_label: "1 شوال 1447".into(),
            use_arabic_indic_digits: false,
            next_prayer: FfiPrayerName::Maghrib,
            next_prayer_at_ms: times.maghrib,
            next_prayer_formatted: "6:33 PM".into(),
            prayers: vec![FfiWidgetPrayerItem {
                name: FfiPrayerName::Maghrib,
                at_ms: times.maghrib,
                formatted: "6:33 PM".into(),
            }],
        },
    )
    .unwrap();
    let parsed = read_widget_snapshot_json(&snap_path).unwrap();
    assert_eq!(parsed.city_name, "Makkah");
    assert_eq!(parsed.prayers.len(), 1);
}

#[test]
fn ffi_real_content_db_queries_pages_tafsir_athkar_and_fts() {
    let real_db = Path::new(env!("CARGO_MANIFEST_DIR"))
        .join("../../apps/ios-native/Resources/content.db");
    assert!(
        real_db.exists(),
        "real content.db must exist at {} (run build-content-db.mjs)",
        real_db.display()
    );

    let dir = TempDir::new().unwrap();
    let user_path = dir.path().join("user.db");
    let core = SadaqaCore::open(
        real_db.to_string_lossy().into_owned(),
        user_path.to_string_lossy().into_owned(),
    )
    .expect("open SadaqaCore with real content.db");

    // 1. Page 1 vs Page 18 return distinct real Quran ayahs with code_v1 + text_qpc_hafs
    let p1 = core.get_mushaf_page(1).expect("page 1");
    let p18 = core.get_mushaf_page(18).expect("page 18");
    assert_eq!(p1.page_number, 1);
    assert_eq!(p18.page_number, 18);
    assert_eq!(p1.ayahs.len(), 7);
    assert!(!p18.ayahs.is_empty());
    assert_ne!(p1.ayahs[0].ayah_number, p18.ayahs[0].ayah_number);
    assert_ne!(p1.ayahs[0].text_qpc_hafs, p18.ayahs[0].text_qpc_hafs);
    assert!(p1.lines.iter().any(|l| !l.code_v1.is_empty()));
    assert!(p18.lines.iter().any(|l| !l.code_v1.is_empty()));
    assert!(!p1.surah_headers.is_empty());

    // 2. Ayah (2, 255) Ayat al-Kursi returns real Tafsir Al-Muyassar + EN translation
    let kursi = core.get_ayah_tafsir(2, 255).expect("tafsir 2:255");
    assert_eq!(kursi.surah, 2);
    assert_eq!(kursi.number_in_surah, 255);
    assert!(
        kursi.tafsir_muyassar_ar.contains("الله") && kursi.tafsir_muyassar_ar.len() > 40,
        "expected real Tafsir Al-Muyassar for 2:255"
    );
    assert!(
        kursi.translation_en.contains("Allah") && kursi.translation_en.len() > 40,
        "expected real EN translation for 2:255"
    );

    // 3. 7 canonical Hisnul Muslim groups with real non-zero item counts
    let groups = core.list_athkar_groups().expect("athkar groups");
    assert_eq!(groups.len(), 7);
    for g in &groups {
        assert!(g.item_count > 0, "group {} must have items", g.group_id);
    }

    // 4. Morning athkar returns >5 real items (and evening, sleep, after_prayer, ruqyah)
    let morning = core.list_athkar_by_category("morning".into()).expect("morning athkar");
    assert!(morning.len() > 5, "expected >5 morning athkar, got {}", morning.len());
    let evening = core.list_athkar_by_category("evening".into()).expect("evening athkar");
    assert!(evening.len() > 5, "expected >5 evening athkar, got {}", evening.len());
    let sleep_items = core.list_athkar_by_category("sleep".into()).expect("sleep athkar");
    assert!(!sleep_items.is_empty());
    for item in &sleep_items {
        assert_ne!(item.category_id, "cat-1", "sleep athkar must never contain waking cat-1");
        assert!(!item.category_name_ar.contains("الِاسْتِيقَاظ") && !item.category_name_ar.contains("الاستيقاظ"));
    }
    assert!(!core.list_athkar_by_category("after_prayer".into()).unwrap().is_empty());
    assert!(!core.list_athkar_by_category("ruqyah".into()).unwrap().is_empty());
    assert!(!core.list_athkar_by_category("travel_weather".into()).unwrap().is_empty());

    // 5. Combined FTS5 returns real hits across Quran + Athkar
    let hits = core.search_content_fts("سبحان الله".into(), 10).expect("fts search");
    assert!(!hits.is_empty());
    assert!(hits.iter().any(|h| h.kind == "ayah"), "expected Quran FTS hit");
    assert!(hits.iter().any(|h| h.kind == "athkar"), "expected Athkar FTS hit");
}
