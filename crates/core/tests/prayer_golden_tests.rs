use chrono::{Duration, NaiveDate};
use sadaqa_core::{
    CalculationMethod, Coordinates, HighLatitudeRule, Madhab, PolarCircleResolution,
    PrayerAdjustments, PrayerConfig, PrayerName, Shafaq, compute_prayer_times,
    compute_sunnah_windows, next_prayer,
};
use serde::Deserialize;
use std::fs;
use std::path::PathBuf;

#[derive(Deserialize)]
struct GoldenFile {
    meta: GoldenMeta,
    cities: Vec<GoldenCity>,
}

#[derive(Deserialize)]
struct GoldenMeta {
    year: i32,
    city_count: usize,
    days_per_city: usize,
    total_vectors: usize,
}

#[derive(Deserialize)]
struct GoldenCity {
    id: String,
    lat: f64,
    lng: f64,
    tz: String,
    method: CalculationMethod,
    madhab: Madhab,
    hlr: HighLatitudeRule,
    days: Vec<[i64; 6]>,
}

#[test]
fn prayer_golden_50x365_exact_minute_parity() {
    let fixture_path = PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("tests/fixtures/prayer_golden_50x365.json");
    let raw = fs::read_to_string(&fixture_path).expect("read prayer_golden_50x365.json");
    let golden: GoldenFile = serde_json::from_str(&raw).expect("parse prayer_golden_50x365.json");

    assert_eq!(golden.meta.year, 2026);
    assert_eq!(golden.meta.city_count, 50);
    assert_eq!(golden.meta.days_per_city, 365);
    assert_eq!(golden.meta.total_vectors, 18_250);
    assert_eq!(golden.cities.len(), 50);

    let start = NaiveDate::from_ymd_opt(2026, 1, 1).unwrap();
    let names = ["fajr", "sunrise", "dhuhr", "asr", "maghrib", "isha"];
    let mut checked = 0usize;

    for city in &golden.cities {
        assert_eq!(city.days.len(), 365, "city {} must have 365 days", city.id);
        let cfg = PrayerConfig {
            coords: Coordinates {
                lat: city.lat,
                lng: city.lng,
            },
            method: city.method,
            madhab: city.madhab,
            high_latitude_rule: city.hlr,
            polar_circle_resolution: PolarCircleResolution::AqrabBalad,
            shafaq: Shafaq::General,
            adjustments: PrayerAdjustments::default(),
        };

        for (day_idx, expected_mins) in city.days.iter().enumerate() {
            let date = start + Duration::days(day_idx as i64);
            let actual = compute_prayer_times(
                date.year(),
                date.month(),
                date.day(),
                &cfg,
            )
            .unwrap_or_else(|e| panic!("failed {} on {date}: {e}", city.id));

            let actual_mins = [
                actual.fajr.div_euclid(60_000),
                actual.sunrise.div_euclid(60_000),
                actual.dhuhr.div_euclid(60_000),
                actual.asr.div_euclid(60_000),
                actual.maghrib.div_euclid(60_000),
                actual.isha.div_euclid(60_000),
            ];

            for i in 0..6 {
                assert_eq!(
                    actual_mins[i], expected_mins[i],
                    "mismatch city={} tz={} date={} prayer={} (diff={}m)",
                    city.id,
                    city.tz,
                    date,
                    names[i],
                    actual_mins[i] - expected_mins[i]
                );
            }
            checked += 1;
        }
    }

    assert_eq!(checked, 18_250);
}

#[test]
fn sunnah_windows_and_next_prayer_ordering() {
    let cfg = PrayerConfig::new(
        Coordinates {
            lat: 21.4225,
            lng: 39.8262,
        },
        CalculationMethod::UmmAlQura,
    );
    let day = compute_prayer_times(2026, 3, 20, &cfg).unwrap();
    let sunnah = compute_sunnah_windows(2026, 3, 20, &cfg).unwrap();
    assert!(sunnah.duha > day.sunrise && sunnah.duha < sunnah.duha_end);
    assert!(sunnah.duha_end < day.maghrib);
    assert!(sunnah.midnight > day.maghrib && sunnah.midnight < sunnah.last_third);
    assert!(sunnah.last_third < sunnah.next_fajr);

    // 1 minute after Fajr -> next is Sunrise, previous is Fajr
    let info = next_prayer(day.fajr + 60_000, "Asia/Riyadh", &cfg).unwrap();
    assert_eq!(info.previous_name, PrayerName::Fajr);
    assert_eq!(info.next_name, PrayerName::Sunrise);
}

use chrono::Datelike;
