use rusqlite::Connection;
use sadaqa_core::ffi::{FfiUserProgress, SadaqaCore};
use sadaqa_core::{
    ALERT_PLAN_SCHEMA_VERSION, AlertKindV1, AlertPlanRequestV1, AlertPlanV1, AlertPreferencesV1,
    CONTENT_SCHEMA_SQL, CalculationMethod, Coordinates, DigitMode, MAX_ALERT_SLOTS,
    PRAYER_ID_PREFIX, PrayerConfig, PrayerName, REMINDER_ID_PREFIX,
    WIDGET_SNAPSHOT_SCHEMA_VERSION, WidgetPreferencesV1, WidgetReadingProgressV1,
    WidgetSnapshotRequestV1, WidgetSnapshotV1, build_widget_snapshot_v1,
    build_widget_snapshot_v1_json, plan_alerts_v1, plan_alerts_v1_json, stable_prayer_alert_id,
    stable_reminder_alert_id,
};
use std::collections::HashSet;
use tempfile::TempDir;

const GOLDEN_WIDGET_WESTERN: &str = include_str!("golden/widget_snapshot_v1_western.json");
const GOLDEN_WIDGET_ARABIC_POST_MAGHRIB: &str =
    include_str!("golden/widget_snapshot_v1_arabic_indic_post_maghrib.json");
const GOLDEN_ALERT_BUDGET_CAP: &str = include_str!("golden/alert_plan_v1_budget_cap.json");

/// 2026-04-01T10:30:00Z = 12:30 PM Africa/Cairo (Wednesday, pre-Maghrib).
const NOW_PRE_MAGHRIB_MS: i64 = 1_775_039_400_000;
/// 2026-04-01T17:30:00Z = 7:30 PM Africa/Cairo (Wednesday evening, post-Maghrib).
const NOW_POST_MAGHRIB_MS: i64 = 1_775_064_600_000;

fn cairo_config() -> PrayerConfig {
    PrayerConfig::new(
        Coordinates {
            lat: 30.0444,
            lng: 31.2357,
        },
        CalculationMethod::Egyptian,
    )
}

fn western_widget_request() -> WidgetSnapshotRequestV1 {
    WidgetSnapshotRequestV1 {
        now_utc_ms: NOW_PRE_MAGHRIB_MS,
        tz_id: "Africa/Cairo".into(),
        locale: "en-US".into(),
        city_name: "Cairo".into(),
        prayer_config: cairo_config(),
        preferences: WidgetPreferencesV1 {
            digit_mode: DigitMode::Western,
            hijri_offset: 0,
            rollover_at_maghrib: true,
        },
        reading_progress: Some(WidgetReadingProgressV1 {
            page: 42,
            surah: Some(2),
            ayah_number: Some(255),
            updated_at_utc_ms: 1_775_035_000_000,
        }),
    }
}

fn arabic_post_maghrib_widget_request() -> WidgetSnapshotRequestV1 {
    WidgetSnapshotRequestV1 {
        now_utc_ms: NOW_POST_MAGHRIB_MS,
        tz_id: "Africa/Cairo".into(),
        locale: "ar-EG".into(),
        city_name: "القاهرة".into(),
        prayer_config: cairo_config(),
        preferences: WidgetPreferencesV1 {
            digit_mode: DigitMode::ArabicIndic,
            hijri_offset: -1,
            rollover_at_maghrib: true,
        },
        reading_progress: Some(WidgetReadingProgressV1 {
            page: 293,
            surah: Some(18),
            ayah_number: Some(1),
            updated_at_utc_ms: 1_775_060_000_000,
        }),
    }
}

fn budget_cap_alert_request() -> AlertPlanRequestV1 {
    AlertPlanRequestV1 {
        now_utc_ms: NOW_PRE_MAGHRIB_MS,
        tz_id: "Africa/Cairo".into(),
        locale: "en-US".into(),
        prayer_config: cairo_config(),
        horizon_days: 10,
        max_slots: 99, // proves strict <=58 clamping
        preferences: AlertPreferencesV1 {
            enabled_prayers: vec![
                PrayerName::Fajr,
                PrayerName::Dhuhr,
                PrayerName::Asr,
                PrayerName::Maghrib,
                PrayerName::Isha,
            ],
            pre_adhan_minutes: 10,
            digit_mode: DigitMode::Western,
            hijri_offset: 0,
            friday_alkahf_enabled: true,
            sunnah_mon_thu_enabled: true,
            white_days_enabled: true,
            athkar_enabled: true,
            sound_clip: "makkah_adhan.caf".into(),
            fajr_alarm_kit_opt_in: true,
        },
        existing_pending_ids: vec![
            "athar.prayer.deadbeef00000001".into(),
            "athar.reminder.cafebabe00000002".into(),
            "other.app.notification.keep".into(),
        ],
    }
}

#[test]
fn golden_widget_snapshot_v1_western_exact_match() {
    let req = western_widget_request();
    let json = build_widget_snapshot_v1_json(&req).expect("build western widget snapshot");
    assert_eq!(json.trim(), GOLDEN_WIDGET_WESTERN.trim());

    let snap: WidgetSnapshotV1 = serde_json::from_str(&json).expect("parse western snapshot");
    assert_eq!(snap.schema_version, WIDGET_SNAPSHOT_SCHEMA_VERSION);
    assert_eq!(snap.digit_mode, DigitMode::Western);
    assert!(!snap.hijri_date.is_post_maghrib);
    assert_eq!(snap.hijri_date.islamic_day_name, "الأربعاء");
    assert_eq!(snap.daily_prayers.len(), 6);
    assert!(snap.next_prayer.id.starts_with(PRAYER_ID_PREFIX));
    assert!(
        snap.next_prayer.formatted_12h.ends_with("AM")
            || snap.next_prayer.formatted_12h.ends_with("PM")
    );
    assert!(
        !snap
            .next_prayer
            .formatted_12h
            .chars()
            .any(|c| ('٠'..='٩').contains(&c))
    );
}

#[test]
fn golden_widget_snapshot_v1_arabic_indic_post_maghrib_exact_match() {
    let req = arabic_post_maghrib_widget_request();
    let json = build_widget_snapshot_v1_json(&req).expect("build arabic post-maghrib snapshot");
    assert_eq!(json.trim(), GOLDEN_WIDGET_ARABIC_POST_MAGHRIB.trim());

    let snap: WidgetSnapshotV1 = serde_json::from_str(&json).expect("parse arabic snapshot");
    assert_eq!(snap.schema_version, WIDGET_SNAPSHOT_SCHEMA_VERSION);
    assert_eq!(snap.digit_mode, DigitMode::ArabicIndic);
    assert!(snap.hijri_date.is_post_maghrib);
    // Wednesday after Maghrib rolls over to Thursday ("الخميس")
    assert_eq!(snap.hijri_date.islamic_day_name, "الخميس");
    assert_eq!(snap.hijri_date.hijri_offset, -1);
    assert!(
        snap.hijri_date
            .formatted_label
            .chars()
            .any(|c| ('٠'..='٩').contains(&c))
    );
    assert!(
        !snap
            .next_prayer
            .formatted_12h
            .chars()
            .any(|c| c.is_ascii_digit())
    );
}

#[test]
fn golden_alert_plan_v1_budget_cap_exact_match() {
    let req = budget_cap_alert_request();
    let json_a = plan_alerts_v1_json(&req).expect("plan alerts run A");
    let json_b = plan_alerts_v1_json(&req).expect("plan alerts run B");
    assert_eq!(json_a, json_b, "planner must be 100% deterministic across runs");
    assert_eq!(json_a.trim(), GOLDEN_ALERT_BUDGET_CAP.trim());

    let plan: AlertPlanV1 = serde_json::from_str(&json_a).expect("parse alert plan");
    assert_eq!(plan.schema_version, ALERT_PLAN_SCHEMA_VERSION);
    assert_eq!(plan.max_slots as usize, MAX_ALERT_SLOTS);
    assert!(
        plan.total_candidates > 100,
        "expected >100 candidates, got {}",
        plan.total_candidates
    );
    assert!(plan.slots.len() <= MAX_ALERT_SLOTS);
    assert_eq!(plan.slots.len(), MAX_ALERT_SLOTS);

    // Zero duplicate IDs + strictly chronological order
    let mut seen = HashSet::new();
    for pair in plan.slots.windows(2) {
        assert!(
            pair[0].trigger_utc_ms <= pair[1].trigger_utc_ms,
            "slots must be sorted by trigger_utc_ms"
        );
    }
    for slot in &plan.slots {
        assert!(seen.insert(slot.id.clone()), "duplicate id: {}", slot.id);
        match slot.kind {
            AlertKindV1::Adhan | AlertKindV1::PreAdhan => {
                assert!(slot.id.starts_with(PRAYER_ID_PREFIX));
            }
            _ => assert!(slot.id.starts_with(REMINDER_ID_PREFIX)),
        }
    }

    // All 48 obligatory prayers over 10 days (3 remaining today + 9*5) are preserved (0 evicted)
    let adhan_count = plan
        .slots
        .iter()
        .filter(|s| s.kind == AlertKindV1::Adhan)
        .count();
    assert_eq!(adhan_count, 48);

    // Atomic removal touches only managed athar.* IDs
    assert_eq!(
        plan.ids_to_remove,
        vec![
            "athar.prayer.deadbeef00000001".to_string(),
            "athar.reminder.cafebabe00000002".to_string(),
        ]
    );
}

#[test]
fn obligatory_prayers_are_never_evicted_by_lower_priority_reminders() {
    let mut req = budget_cap_alert_request();
    req.horizon_days = 15; // 73+ obligatory prayers + 100+ lower-priority reminders
    let plan = plan_alerts_v1(&req).expect("plan 15-day saturated alerts");
    assert!(plan.total_candidates > 150);
    assert_eq!(plan.slots.len(), MAX_ALERT_SLOTS);
    assert!(
        plan.slots.iter().all(|s| s.kind == AlertKindV1::Adhan),
        "when obligatory prayers >= 58, no lower-priority reminder may evict an obligatory prayer"
    );
}

#[test]
fn white_days_respect_hijri_offset_clamping_and_stable_ids() {
    let id_a = stable_prayer_alert_id("2026-04-01", PrayerName::Fajr, 0);
    let id_b = stable_prayer_alert_id("2026-04-01", PrayerName::Fajr, 0);
    let id_pre = stable_prayer_alert_id("2026-04-01", PrayerName::Fajr, 10);
    assert_eq!(id_a, id_b);
    assert_ne!(id_a, id_pre);
    assert!(id_a.starts_with(PRAYER_ID_PREFIX));
    assert_eq!(id_a.len(), PRAYER_ID_PREFIX.len() + 16);

    let rem_a = stable_reminder_alert_id("2026-04-03", AlertKindV1::FridayAlKahf);
    let rem_b = stable_reminder_alert_id("2026-04-03", AlertKindV1::FridayAlKahf);
    assert_eq!(rem_a, rem_b);
    assert!(rem_a.starts_with(REMINDER_ID_PREFIX));
    assert_eq!(rem_a.len(), REMINDER_ID_PREFIX.len() + 16);

    // 2026-04-01 is 13 Shawwal 1447 AH (offset 0) -> White Days reminders on Apr 1 (for 14th) and Apr 2 (for 15th)
    let mut req = AlertPlanRequestV1 {
        now_utc_ms: NOW_PRE_MAGHRIB_MS,
        tz_id: "Africa/Cairo".into(),
        locale: "en-US".into(),
        prayer_config: cairo_config(),
        horizon_days: 7,
        max_slots: 58,
        preferences: AlertPreferencesV1 {
            enabled_prayers: vec![],
            white_days_enabled: true,
            hijri_offset: 0,
            ..AlertPreferencesV1::default()
        },
        existing_pending_ids: vec![],
    };
    let plan_zero = plan_alerts_v1(&req).expect("white days offset 0");
    let days_zero: Vec<String> = plan_zero.slots.iter().map(|s| s.day_key.clone()).collect();
    assert!(!days_zero.is_empty());

    req.preferences.hijri_offset = -2;
    let plan_minus2 = plan_alerts_v1(&req).expect("white days offset -2");
    let days_minus2: Vec<String> = plan_minus2.slots.iter().map(|s| s.day_key.clone()).collect();
    assert_ne!(days_zero, days_minus2);

    // Out-of-range offset -9 clamps identically to -2
    req.preferences.hijri_offset = -9;
    let plan_clamped = plan_alerts_v1(&req).expect("white days offset clamped");
    assert_eq!(plan_minus2.slots, plan_clamped.slots);
}

#[test]
fn ffi_build_widget_snapshot_v1_and_plan_alerts_v1_sync_roundtrip() {
    let dir = TempDir::new().expect("tempdir");
    let content_path = dir.path().join("content.db");
    let user_path = dir.path().join("user.db");
    {
        let conn = Connection::open(&content_path).expect("content.db");
        conn.execute_batch(CONTENT_SCHEMA_SQL)
            .expect("content schema");
    }

    let core = SadaqaCore::open(
        content_path.to_string_lossy().into_owned(),
        user_path.to_string_lossy().into_owned(),
    )
    .expect("open SadaqaCore");

    core.save_reading_progress(FfiUserProgress {
        uuid: "p-1".into(),
        page: 42,
        line_number: 1,
        surah: Some(2),
        ayah_number: Some(255),
        updated_at: 1_775_035_000_000,
    })
    .expect("save reading progress");

    // Omit reading_progress in FFI request -> SadaqaCore hydrates it from user.db
    let mut widget_req = western_widget_request();
    widget_req.reading_progress = None;
    let widget_req_json = serde_json::to_string(&widget_req).expect("serialize widget req");
    let widget_out = core
        .build_widget_snapshot_v1(widget_req_json)
        .expect("FFI build_widget_snapshot_v1");
    assert_eq!(widget_out.trim(), GOLDEN_WIDGET_WESTERN.trim());

    let alert_req_json =
        serde_json::to_string(&budget_cap_alert_request()).expect("serialize alert req");
    let alert_out = core
        .plan_alerts_v1(alert_req_json)
        .expect("FFI plan_alerts_v1");
    assert_eq!(alert_out.trim(), GOLDEN_ALERT_BUDGET_CAP.trim());

    // Direct pure builder matches FFI output byte-for-byte
    let pure_snap = build_widget_snapshot_v1(&western_widget_request()).expect("pure builder");
    let ffi_snap: WidgetSnapshotV1 = serde_json::from_str(&widget_out).expect("parse ffi snap");
    assert_eq!(pure_snap, ffi_snap);
}
