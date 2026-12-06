use rusqlite::Connection;
use sadaqa_core::{
    BookmarkRecord, CONTENT_SCHEMA_SQL, Coordinates, HijriDate, PrayerName, SalahLogEntry,
    SalahName, SalahStatus, SqliteStorage, StoragePort, UserProgress, WidgetPrayerItem,
    WidgetSnapshot, clamp_hijri_offset, distance_to_kaaba_km, format_hm_12h, format_time_12h,
    from_hijri, fts_query, month_name_ar, normalize_arabic_strict, qibla_bearing,
    read_widget_snapshot_json, to_12h, to_hijri, to_hijri_for_instant, to_hijri_with_offset,
    write_widget_snapshot_json,
};
use serde::Deserialize;
use std::fs;
use std::path::{Path, PathBuf};
use tempfile::TempDir;

fn build_seeded_content_db(path: &Path) {
    let conn = Connection::open(path).expect("create content.db");
    conn.execute_batch(CONTENT_SCHEMA_SQL)
        .expect("apply content_schema.sql");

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
        [normalize_arabic_strict("بِسْمِ اللَّهِ الرَّحْمَـٰنِ الرَّحِيمِ")],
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
         VALUES (10, 'dhikr-1', 'morning', 1, 'أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ', 1)",
        [],
    )
    .unwrap();
    conn.execute(
        "INSERT INTO fts_athkar (rowid, text_norm) VALUES (10, ?1)",
        [normalize_arabic_strict("أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ")],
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
fn content_db_ro_enforcement_and_user_db_rw_v2_hooks() {
    let dir = TempDir::new().unwrap();
    let content_path = dir.path().join("content.db");
    let user_path = dir.path().join("user.db");
    build_seeded_content_db(&content_path);

    let storage = SqliteStorage::open(&content_path, &user_path).expect("open split storage");

    // 1. content.db must reject any write (RO enforcement)
    let write_err = storage.content_conn().execute(
        "INSERT INTO meta (key, value) VALUES ('tamper', '1')",
        [],
    );
    assert!(write_err.is_err(), "content.db must reject writes");

    // 2. All 7 Hisnul Muslim athkar_groups are seeded
    let group_count: i64 = storage
        .content_conn()
        .query_row("SELECT COUNT(*) FROM athkar_groups", [], |r| r.get(0))
        .unwrap();
    assert_eq!(group_count, 7);

    // 3. user.db is in WAL mode
    let journal_mode: String = storage
        .user_conn()
        .query_row("PRAGMA journal_mode", [], |r| r.get(0))
        .unwrap();
    assert_eq!(journal_mode.to_lowercase(), "wal");

    // 4. Read content.db through StoragePort
    let surah = storage.get_surah(1).unwrap().expect("surah 1");
    assert_eq!(surah.name_ar, "الفاتحة");
    let ayah = storage.get_ayah(1).unwrap().expect("ayah 1");
    assert_eq!(ayah.surah, 1);

    // 5. FTS5 Arabic search parity (with diacritics, hamza variants, prefix)
    let ayah_hits = storage.search_ayahs("الرَّحْمَن", 10).unwrap();
    assert_eq!(ayah_hits.len(), 1);
    assert_eq!(ayah_hits[0].ayah_number, 1);

    let athkar_hits = storage.search_athkar("اصبحنا الملك", 10).unwrap();
    assert_eq!(athkar_hits.len(), 1);
    assert_eq!(athkar_hits[0].item_id, "dhikr-1");

    let city_hits = storage.search_cities("مكه", 10).unwrap();
    assert_eq!(city_hits.len(), 1);
    assert_eq!(city_hits[0].name_en, "Makkah");

    // 6. user.db RW operations + Rust bounds validation
    let bad_progress = UserProgress {
        uuid: "p1".into(),
        page: 605,
        line_number: 1,
        surah: Some(1),
        ayah_number: Some(1),
        updated_at: 1000,
    };
    assert!(storage.save_progress(&bad_progress).is_err());

    let good_progress = UserProgress {
        uuid: "p1".into(),
        page: 1,
        line_number: 3,
        surah: Some(1),
        ayah_number: Some(1),
        updated_at: 1000,
    };
    storage.save_progress(&good_progress).unwrap();
    assert_eq!(storage.get_progress().unwrap(), Some(good_progress));

    storage
        .upsert_bookmark(&BookmarkRecord {
            uuid: "bm-1".into(),
            page: 1,
            line_number: Some(1),
            ayah_number: Some(1),
            label_ar: Some("الفاتحة".into()),
            created_at: 1000,
            updated_at: 1000,
            deleted: false,
        })
        .unwrap();
    assert_eq!(storage.list_bookmarks().unwrap().len(), 1);

    storage
        .set_setting("use_arabic_indic_digits", "false", 1000)
        .unwrap();
    assert_eq!(
        storage.get_setting("use_arabic_indic_digits").unwrap().as_deref(),
        Some("false")
    );

    // 7. V2.0 reserved hooks: salah_log (all 4 states) & empty exemption_ranges
    let states = [
        ("s1", SalahName::Fajr, SalahStatus::Prayed),
        ("s2", SalahName::Dhuhr, SalahStatus::Late),
        ("s3", SalahName::Asr, SalahStatus::Missed),
        ("s4", SalahName::Maghrib, SalahStatus::Exempt),
    ];
    for (idx, (uuid, prayer_name, status)) in states.into_iter().enumerate() {
        storage
            .log_salah(&SalahLogEntry {
                uuid: uuid.into(),
                day_key: "2026-03-20".into(),
                prayer_name,
                status,
                logged_at: 1_773_964_800_000 + idx as i64 * 1000,
                updated_at: 1_773_964_800_000 + idx as i64 * 1000,
                deleted: false,
            })
            .unwrap();
    }
    let logged = storage.list_salah_log("2026-03-20").unwrap();
    assert_eq!(logged.len(), 4);
    assert_eq!(logged[0].status, SalahStatus::Prayed);
    assert_eq!(logged[1].status, SalahStatus::Late);
    assert_eq!(logged[2].status, SalahStatus::Missed);
    assert_eq!(logged[3].status, SalahStatus::Exempt);
    assert!(storage.list_exemption_ranges().unwrap().is_empty());
}

#[test]
fn arabic_normalizer_5_step_parity() {
    // Tashkeel + tatweel + alef variants + teh marbuta + alef maksura + punct
    assert_eq!(
        normalize_arabic_strict("بِسْمِ ٱللَّهِ الرَّحْمَـٰنِ الرَّحِيمِ،"),
        "بسم الله الرحمن الرحيم"
    );
    assert_eq!(normalize_arabic_strict("إسلاميةً على مَرْأَى"), "اسلاميه علي مراي");
    // Standalone hamza kept ONLY word-initially
    assert_eq!(normalize_arabic_strict("ءامن السماء شيء"), "ءامن السما شي");
    assert_eq!(
        fts_query("الرحمن الرحيم"),
        Some("\"الرحمن\" \"الرحيم\"*".to_string())
    );
    assert_eq!(fts_query("   ...  "), None);
}

#[derive(Deserialize)]
struct QiblaFixture {
    points: Vec<QiblaPoint>,
}

#[derive(Deserialize)]
struct QiblaPoint {
    name: String,
    lat: f64,
    lng: f64,
    bearing: f64,
    #[serde(rename = "distanceKm")]
    distance_km: f64,
}

#[test]
fn qibla_bearings_match_parity_fixture() {
    let fixture_path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../../tests/parity/fixtures/qibla/bearings.json");
    let raw = fs::read_to_string(&fixture_path).expect("read qibla bearings.json");
    let fixture: QiblaFixture = serde_json::from_str(&raw).expect("parse bearings.json");

    assert_eq!(fixture.points.len(), 9);
    for pt in fixture.points {
        let coords = Coordinates {
            lat: pt.lat,
            lng: pt.lng,
        };
        let b = qibla_bearing(coords).unwrap();
        let d = distance_to_kaaba_km(coords).unwrap();
        assert!(
            (b - pt.bearing).abs() < 1e-9,
            "bearing mismatch for {}: got {}, expected {}",
            pt.name,
            b,
            pt.bearing
        );
        assert!(
            (d - pt.distance_km).abs() < 1e-9,
            "distance mismatch for {}: got {}, expected {}",
            pt.name,
            d,
            pt.distance_km
        );
    }
}

#[test]
fn hijri_conversion_offset_clamping_and_maghrib_rollover() {
    // Anchor: 2023-07-19 = Muharram 1, 1445 AH (Umm al-Qura)
    let h = to_hijri(2023, 7, 19).unwrap();
    assert_eq!(
        h,
        HijriDate {
            year: 1445,
            month: 1,
            day: 1
        }
    );
    assert_eq!(from_hijri(h).unwrap(), (2023, 7, 19));
    assert_eq!(month_name_ar(9).unwrap(), "رمضان");

    // ±2 day offset clamping
    assert_eq!(clamp_hijri_offset(5), 2);
    assert_eq!(clamp_hijri_offset(-5), -2);
    let plus2 = to_hijri_with_offset(2023, 7, 19, 5).unwrap();
    assert_eq!(plus2.day, 3);
    let minus1 = to_hijri_with_offset(2023, 7, 19, -1).unwrap();
    assert_eq!(minus1.year, 1444);
    assert_eq!(minus1.month, 12);

    // Maghrib rollover: 2023-07-19 15:00 UTC = 18:00 Riyadh
    let maghrib_ms = 1_689_778_800_000_i64; // 2023-07-19T15:00:00Z
    let before = to_hijri_for_instant(maghrib_ms - 60_000, maghrib_ms, "Asia/Riyadh", 0, true).unwrap();
    let after = to_hijri_for_instant(maghrib_ms + 60_000, maghrib_ms, "Asia/Riyadh", 0, true).unwrap();
    let no_roll = to_hijri_for_instant(maghrib_ms + 60_000, maghrib_ms, "Asia/Riyadh", 0, false).unwrap();
    assert_eq!(before.day, 1);
    assert_eq!(after.day, 2);
    assert_eq!(no_roll.day, 1);
}

#[test]
fn atomic_widget_snapshot_and_digit_formatting() {
    // 12h Western default + Arabic-Indic toggle
    assert_eq!(format_hm_12h(0, 5, false), "12:05 AM");
    assert_eq!(format_hm_12h(14, 34, false), "2:34 PM");
    assert_eq!(format_hm_12h(14, 34, true), "٢:٣٤ PM");
    assert_eq!(to_12h("14:34", false).as_deref(), Some("2:34 PM"));
    assert_eq!(to_12h("١٤:٣٤", true).as_deref(), Some("٢:٣٤ PM"));

    // 2026-03-28T18:27:00Z in Europe/London (UTC+0 before DST) -> 6:27 PM
    let maghrib_ms = 1_774_722_420_000_i64;
    assert_eq!(
        format_time_12h(maghrib_ms, "Europe/London", false).unwrap(),
        "6:27 PM"
    );
    assert_eq!(
        format_time_12h(maghrib_ms, "Europe/London", true).unwrap(),
        "٦:٢٧ PM"
    );

    let dir = TempDir::new().unwrap();
    let snap_path = dir.path().join("widget_snapshot.json");
    let snap = WidgetSnapshot {
        schema_version: 1,
        generated_at_ms: 1_774_700_000_000,
        city_name: "Makkah".into(),
        timezone: "Asia/Riyadh".into(),
        hijri_date_label: "9 شوال 1447".into(),
        use_arabic_indic_digits: false,
        next_prayer: PrayerName::Maghrib,
        next_prayer_at_ms: maghrib_ms,
        next_prayer_formatted: "6:27 PM".into(),
        prayers: vec![WidgetPrayerItem {
            name: PrayerName::Maghrib,
            at_ms: maghrib_ms,
            formatted: "6:27 PM".into(),
        }],
    };

    write_widget_snapshot_json(&snap_path, &snap).unwrap();
    let read_back = read_widget_snapshot_json(&snap_path).unwrap();
    assert_eq!(read_back, snap);

    // Ensure no leftover .tmp files remain after atomic rename
    let entries: Vec<_> = fs::read_dir(dir.path())
        .unwrap()
        .map(|e| e.unwrap().file_name().to_string_lossy().into_owned())
        .collect();
    assert_eq!(entries, vec!["widget_snapshot.json"]);
}
