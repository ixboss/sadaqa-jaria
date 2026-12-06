//! Pure-Rust Batoul Apps Adhan v4.4.6 prayer/sunnah engine, Qibla bearing &
//! distance, and unified 12-hour Western / Arabic-Indic time formatter.

use crate::prayer_math::{SolarTime, day_of_year};
use crate::prayer_polar::{
    add_minutes_ms, add_seconds_ms, resolve_polar_circle, rounded_minute_ms,
    season_adjusted_evening_twilight, season_adjusted_morning_twilight, time_components_utc_ms,
};
use crate::{CoreError, CoreResult};
use chrono::{DateTime, Datelike, Duration, NaiveDate};
use chrono_tz::Tz;
use std::str::FromStr;

pub use crate::prayer_format::{
    KAABA_LAT, KAABA_LNG, distance_to_kaaba_km, format_hm_12h, format_time_12h, qibla_bearing,
    to_12h, to_arabic_indic_digits,
};
pub use crate::prayer_types::{
    CalculationMethod, Coordinates, DayPrayerTimes, HighLatitudeRule, Madhab, NextPrayerInfo,
    PolarCircleResolution, PrayerAdjustments, PrayerConfig, PrayerName, Rounding, Shafaq,
    SunnahWindows,
};

const HIGH_LATITUDE_THRESHOLD: f64 = 55.0;

struct MethodSpec {
    fajr_angle: f64,
    isha_angle: f64,
    isha_interval: i32,
    maghrib_angle: f64,
    method_adjustments: PrayerAdjustments,
    rounding: Rounding,
}

fn method_spec(method: CalculationMethod) -> MethodSpec {
    let mut adj = PrayerAdjustments::default();
    let mut rounding = Rounding::Nearest;
    let (fajr_angle, isha_angle, isha_interval, maghrib_angle) = match method {
        CalculationMethod::MuslimWorldLeague => {
            adj.dhuhr = 1;
            (18.0, 17.0, 0, 0.0)
        }
        CalculationMethod::Egyptian => {
            adj.dhuhr = 1;
            (19.5, 17.5, 0, 0.0)
        }
        CalculationMethod::Karachi => {
            adj.dhuhr = 1;
            (18.0, 18.0, 0, 0.0)
        }
        CalculationMethod::UmmAlQura => (18.5, 0.0, 90, 0.0),
        CalculationMethod::Dubai => {
            adj.sunrise = -3;
            adj.dhuhr = 3;
            adj.asr = 3;
            adj.maghrib = 3;
            (18.2, 18.2, 0, 0.0)
        }
        CalculationMethod::MoonsightingCommittee => {
            adj.dhuhr = 5;
            adj.maghrib = 3;
            (18.0, 18.0, 0, 0.0)
        }
        CalculationMethod::NorthAmerica => {
            adj.dhuhr = 1;
            (15.0, 15.0, 0, 0.0)
        }
        CalculationMethod::Kuwait => (18.0, 17.5, 0, 0.0),
        CalculationMethod::Qatar => (18.0, 0.0, 90, 0.0),
        CalculationMethod::Singapore => {
            adj.dhuhr = 1;
            rounding = Rounding::Up;
            (20.0, 18.0, 0, 0.0)
        }
        CalculationMethod::Tehran => (17.7, 14.0, 0, 4.5),
        CalculationMethod::Turkey => {
            adj.sunrise = -7;
            adj.dhuhr = 5;
            adj.asr = 4;
            adj.maghrib = 7;
            (18.0, 17.0, 0, 0.0)
        }
    };
    MethodSpec {
        fajr_angle,
        isha_angle,
        isha_interval,
        maghrib_angle,
        method_adjustments: adj,
        rounding,
    }
}

fn night_portions(rule: HighLatitudeRule, fajr_angle: f64, isha_angle: f64) -> (f64, f64) {
    match rule {
        HighLatitudeRule::MiddleOfTheNight => (0.5, 0.5),
        HighLatitudeRule::SeventhOfTheNight => (1.0 / 7.0, 1.0 / 7.0),
        HighLatitudeRule::TwilightAngle => (fajr_angle / 60.0, isha_angle / 60.0),
    }
}

/// Compute the 6 daily prayer instants (UTC epoch milliseconds) for a civil date.
pub fn compute_prayer_times(
    year: i32,
    month: u32,
    day: u32,
    config: &PrayerConfig,
) -> CoreResult<DayPrayerTimes> {
    let coords = config.coords.validate()?;
    let date = NaiveDate::from_ymd_opt(year, month, day)
        .ok_or_else(|| CoreError::InvalidInput(format!("invalid date: {year}-{month:02}-{day:02}")))?;
    let spec = method_spec(config.method);

    let mut solar_time = SolarTime::new(date, coords);
    let tomorrow = date + Duration::days(1);
    let mut tomorrow_solar = SolarTime::new(tomorrow, coords);

    let mut dhuhr_opt = time_components_utc_ms(solar_time.transit, date);
    let mut sunrise_opt = time_components_utc_ms(solar_time.sunrise, date);
    let mut sunset_opt = time_components_utc_ms(solar_time.sunset, date);

    if (sunrise_opt.is_none() || sunset_opt.is_none() || tomorrow_solar.sunrise.is_nan())
        && config.polar_circle_resolution != PolarCircleResolution::Unresolved
    {
        let (st, tst) = resolve_polar_circle(config.polar_circle_resolution, date, coords);
        solar_time = st;
        tomorrow_solar = tst;
        dhuhr_opt = time_components_utc_ms(solar_time.transit, date);
        sunrise_opt = time_components_utc_ms(solar_time.sunrise, date);
        sunset_opt = time_components_utc_ms(solar_time.sunset, date);
    }

    let unresolved = |name: &str| {
        CoreError::UnresolvedPrayerTime(format!(
            "{name} at ({},{}) on {year}-{month:02}-{day:02}",
            coords.lat, coords.lng
        ))
    };

    let dhuhr_raw = dhuhr_opt.ok_or_else(|| unresolved("dhuhr"))?;
    let sunrise_raw = sunrise_opt.ok_or_else(|| unresolved("sunrise"))?;
    let sunset_raw = sunset_opt.ok_or_else(|| unresolved("sunset"))?;

    let shadow_len = match config.madhab {
        Madhab::Shafi => 1.0,
        Madhab::Hanafi => 2.0,
    };
    let asr_raw = time_components_utc_ms(solar_time.afternoon(shadow_len), date)
        .ok_or_else(|| unresolved("asr"))?;
    let tomorrow_sunrise = time_components_utc_ms(tomorrow_solar.sunrise, tomorrow)
        .ok_or_else(|| unresolved("tomorrow_sunrise"))?;
    let night_secs = (tomorrow_sunrise - sunset_raw) as f64 / 1000.0;

    let (fajr_portion, isha_portion) =
        night_portions(config.high_latitude_rule, spec.fajr_angle, spec.isha_angle);
    let is_moonsighting = config.method == CalculationMethod::MoonsightingCommittee;

    let mut fajr_opt = time_components_utc_ms(solar_time.hour_angle(-spec.fajr_angle, false), date);
    if is_moonsighting && coords.lat >= HIGH_LATITUDE_THRESHOLD {
        fajr_opt = Some(add_seconds_ms(sunrise_raw, -(night_secs / 7.0)));
    }
    let safe_fajr = if is_moonsighting {
        season_adjusted_morning_twilight(coords.lat, day_of_year(date), year, sunrise_raw)
    } else {
        add_seconds_ms(sunrise_raw, -(fajr_portion * night_secs))
    };
    let fajr_raw = match fajr_opt {
        Some(t) if safe_fajr <= t => t,
        _ => safe_fajr,
    };

    let isha_raw = if spec.isha_interval > 0 {
        add_minutes_ms(sunset_raw, i64::from(spec.isha_interval))
    } else {
        let mut isha_opt =
            time_components_utc_ms(solar_time.hour_angle(-spec.isha_angle, true), date);
        if is_moonsighting && coords.lat >= HIGH_LATITUDE_THRESHOLD {
            isha_opt = Some(add_seconds_ms(sunset_raw, night_secs / 7.0));
        }
        let safe_isha = if is_moonsighting {
            season_adjusted_evening_twilight(
                coords.lat,
                day_of_year(date),
                year,
                sunset_raw,
                config.shafaq,
            )
        } else {
            add_seconds_ms(sunset_raw, isha_portion * night_secs)
        };
        match isha_opt {
            Some(t) if safe_isha >= t => t,
            _ => safe_isha,
        }
    };

    let mut maghrib_raw = sunset_raw;
    if spec.maghrib_angle > 0.0
        && let Some(angle_maghrib) =
            time_components_utc_ms(solar_time.hour_angle(-spec.maghrib_angle, true), date)
        && sunset_raw < angle_maghrib
        && isha_raw > angle_maghrib
    {
        maghrib_raw = angle_maghrib;
    }

    let adj = config.adjustments;
    let madj = spec.method_adjustments;
    Ok(DayPrayerTimes {
        fajr: rounded_minute_ms(
            add_minutes_ms(fajr_raw, i64::from(adj.fajr + madj.fajr)),
            spec.rounding,
        ),
        sunrise: rounded_minute_ms(
            add_minutes_ms(sunrise_raw, i64::from(adj.sunrise + madj.sunrise)),
            spec.rounding,
        ),
        dhuhr: rounded_minute_ms(
            add_minutes_ms(dhuhr_raw, i64::from(adj.dhuhr + madj.dhuhr)),
            spec.rounding,
        ),
        asr: rounded_minute_ms(
            add_minutes_ms(asr_raw, i64::from(adj.asr + madj.asr)),
            spec.rounding,
        ),
        maghrib: rounded_minute_ms(
            add_minutes_ms(maghrib_raw, i64::from(adj.maghrib + madj.maghrib)),
            spec.rounding,
        ),
        isha: rounded_minute_ms(
            add_minutes_ms(isha_raw, i64::from(adj.isha + madj.isha)),
            spec.rounding,
        ),
    })
}

/// Compute Duha, Midnight, and Last Third of the Night windows for a civil date.
pub fn compute_sunnah_windows(
    year: i32,
    month: u32,
    day: u32,
    config: &PrayerConfig,
) -> CoreResult<SunnahWindows> {
    let today = compute_prayer_times(year, month, day, config)?;
    let date = NaiveDate::from_ymd_opt(year, month, day)
        .ok_or_else(|| CoreError::InvalidInput(format!("invalid date: {year}-{month:02}-{day:02}")))?;
    let next_date = date + Duration::days(1);
    let tomorrow =
        compute_prayer_times(next_date.year(), next_date.month(), next_date.day(), config)?;

    let day_len = (today.maghrib - today.sunrise) as f64;
    let night_len = (tomorrow.fajr - today.maghrib) as f64;
    Ok(SunnahWindows {
        duha: today.sunrise + (day_len * 0.25).round() as i64,
        duha_end: today.sunrise + (day_len * 0.5).round() as i64,
        midnight: today.maghrib + (night_len / 2.0).round() as i64,
        last_third: today.maghrib + (2.0 * night_len / 3.0).round() as i64,
        next_fajr: tomorrow.fajr,
    })
}

/// Determine the next and previous prayer across yesterday/today/tomorrow in `tz_name`.
pub fn next_prayer(
    now_epoch_ms: i64,
    tz_name: &str,
    config: &PrayerConfig,
) -> CoreResult<NextPrayerInfo> {
    let tz = Tz::from_str(tz_name).map_err(|_| CoreError::Timezone(tz_name.to_string()))?;
    let dt = DateTime::from_timestamp_millis(now_epoch_ms)
        .ok_or_else(|| CoreError::InvalidInput(format!("invalid epoch ms: {now_epoch_ms}")))?
        .with_timezone(&tz);
    let today = dt.date_naive();
    let mut flat = Vec::with_capacity(18);
    for delta in [-1_i64, 0, 1] {
        let d = today + Duration::days(delta);
        let times = compute_prayer_times(d.year(), d.month(), d.day(), config)?;
        flat.extend_from_slice(&times.all());
    }
    let prev_idx = flat
        .iter()
        .rposition(|(_, at)| *at <= now_epoch_ms)
        .ok_or_else(|| CoreError::UnresolvedPrayerTime("no previous prayer found".into()))?;
    let next_idx = prev_idx + 1;
    if next_idx >= flat.len() {
        return Err(CoreError::UnresolvedPrayerTime(
            "no next prayer found in ±1 day scan".into(),
        ));
    }
    Ok(NextPrayerInfo {
        next_name: flat[next_idx].0,
        next_at_ms: flat[next_idx].1,
        previous_name: flat[prev_idx].0,
        previous_at_ms: flat[prev_idx].1,
    })
}
