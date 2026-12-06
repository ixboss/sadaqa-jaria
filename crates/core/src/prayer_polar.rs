//! Polar circle resolution, seasonal twilight adjustments, and time rounding
//! for Batoul Apps Adhan v4.4.6 parity.

use crate::prayer_math::{SolarTime, is_leap_year, js_round};
use crate::prayer_types::{Coordinates, PolarCircleResolution, Rounding, Shafaq};
use chrono::{Duration, NaiveDate};

const LATITUDE_VARIATION_STEP: f64 = 0.5;
const UNSAFE_LATITUDE: f64 = 65.0;

pub(crate) fn time_components_utc_ms(hours_val: f64, date: NaiveDate) -> Option<i64> {
    if !hours_val.is_finite() {
        return None;
    }
    let hours = hours_val.floor();
    let minutes = ((hours_val - hours) * 60.0).floor();
    let seconds = ((hours_val - (hours + minutes / 60.0)) * 3600.0).floor();
    let base_secs = date.and_hms_opt(0, 0, 0)?.and_utc().timestamp();
    let total_secs = base_secs + (hours as i64) * 3600 + (minutes as i64) * 60 + (seconds as i64);
    Some(total_secs * 1000)
}

#[inline]
pub(crate) fn add_seconds_ms(ms: i64, seconds: f64) -> i64 {
    (ms as f64 + seconds * 1000.0).trunc() as i64
}

#[inline]
pub(crate) fn add_minutes_ms(ms: i64, minutes: i64) -> i64 {
    ms + minutes * 60_000
}

pub(crate) fn rounded_minute_ms(ms: i64, rounding: Rounding) -> i64 {
    let seconds = ms.div_euclid(1000).rem_euclid(60);
    let offset = match rounding {
        Rounding::Nearest => {
            if seconds >= 30 {
                60 - seconds
            } else {
                -seconds
            }
        }
        Rounding::Up => 60 - seconds,
        Rounding::None => 0,
    };
    let shifted = ms + offset * 1000;
    shifted.div_euclid(1000) * 1000
}

fn days_since_solstice(doy: i32, year: i32, latitude: f64) -> i32 {
    let northern_offset = 10;
    let southern_offset = if is_leap_year(year) { 173 } else { 172 };
    let days_in_year = if is_leap_year(year) { 366 } else { 365 };
    if latitude >= 0.0 {
        let mut d = doy + northern_offset;
        if d >= days_in_year {
            d -= days_in_year;
        }
        d
    } else {
        let mut d = doy - southern_offset;
        if d < 0 {
            d += days_in_year;
        }
        d
    }
}

fn seasonal_interp(a: f64, b: f64, c: f64, d: f64, dyy: i32) -> f64 {
    let f = dyy as f64;
    if dyy < 91 {
        a + (b - a) / 91.0 * f
    } else if dyy < 137 {
        b + (c - b) / 46.0 * (f - 91.0)
    } else if dyy < 183 {
        c + (d - c) / 46.0 * (f - 137.0)
    } else if dyy < 229 {
        d + (c - d) / 46.0 * (f - 183.0)
    } else if dyy < 275 {
        c + (b - c) / 46.0 * (f - 229.0)
    } else {
        b + (a - b) / 91.0 * (f - 275.0)
    }
}

pub(crate) fn season_adjusted_morning_twilight(
    latitude: f64,
    doy: i32,
    year: i32,
    sunrise_ms: i64,
) -> i64 {
    let abs_lat = latitude.abs();
    let a = 75.0 + 28.65 / 55.0 * abs_lat;
    let b = 75.0 + 19.44 / 55.0 * abs_lat;
    let c = 75.0 + 32.74 / 55.0 * abs_lat;
    let d = 75.0 + 48.1 / 55.0 * abs_lat;
    let adj = seasonal_interp(a, b, c, d, days_since_solstice(doy, year, latitude));
    add_seconds_ms(sunrise_ms, js_round(adj * -60.0))
}

pub(crate) fn season_adjusted_evening_twilight(
    latitude: f64,
    doy: i32,
    year: i32,
    sunset_ms: i64,
    shafaq: Shafaq,
) -> i64 {
    let abs_lat = latitude.abs();
    let (a, b, c, d) = match shafaq {
        Shafaq::Ahmer => (
            62.0 + 17.4 / 55.0 * abs_lat,
            62.0 - 7.16 / 55.0 * abs_lat,
            62.0 + 5.12 / 55.0 * abs_lat,
            62.0 + 19.44 / 55.0 * abs_lat,
        ),
        Shafaq::Abyad => (
            75.0 + 25.6 / 55.0 * abs_lat,
            75.0 + 7.16 / 55.0 * abs_lat,
            75.0 + 36.84 / 55.0 * abs_lat,
            75.0 + 81.84 / 55.0 * abs_lat,
        ),
        Shafaq::General => (
            75.0 + 25.6 / 55.0 * abs_lat,
            75.0 + 2.05 / 55.0 * abs_lat,
            75.0 - 9.21 / 55.0 * abs_lat,
            75.0 + 6.14 / 55.0 * abs_lat,
        ),
    };
    let adj = seasonal_interp(a, b, c, d, days_since_solstice(doy, year, latitude));
    add_seconds_ms(sunset_ms, js_round(adj * 60.0))
}

pub(crate) fn resolve_polar_circle(
    resolver: PolarCircleResolution,
    date: NaiveDate,
    coords: Coordinates,
) -> (SolarTime, SolarTime) {
    let tomorrow = date + Duration::days(1);
    let default = (SolarTime::new(date, coords), SolarTime::new(tomorrow, coords));
    match resolver {
        PolarCircleResolution::Unresolved => default,
        PolarCircleResolution::AqrabYaum => aqrab_yaum(coords, date).unwrap_or(default),
        PolarCircleResolution::AqrabBalad => {
            let sign = if coords.lat > 0.0 {
                1.0
            } else if coords.lat < 0.0 {
                -1.0
            } else {
                0.0
            };
            aqrab_balad(coords, date, coords.lat - sign * LATITUDE_VARIATION_STEP)
                .unwrap_or(default)
        }
    }
}

fn aqrab_yaum(coords: Coordinates, date: NaiveDate) -> Option<(SolarTime, SolarTime)> {
    let mut days_added: i64 = 1;
    let mut direction: i64 = 1;
    while days_added <= 183 {
        let test_date = date + Duration::days(direction * days_added);
        let tomorrow = test_date + Duration::days(1);
        let st = SolarTime::new(test_date, coords);
        let tst = SolarTime::new(tomorrow, coords);
        if st.is_valid() && tst.is_valid() {
            return Some((st, tst));
        }
        if direction < 0 {
            days_added += 1;
        }
        direction = -direction;
    }
    None
}

fn aqrab_balad(
    coords: Coordinates,
    date: NaiveDate,
    mut latitude: f64,
) -> Option<(SolarTime, SolarTime)> {
    let tomorrow = date + Duration::days(1);
    loop {
        let c = Coordinates {
            lat: latitude,
            lng: coords.lng,
        };
        let st = SolarTime::new(date, c);
        let tst = SolarTime::new(tomorrow, c);
        if st.is_valid() && tst.is_valid() {
            return Some((st, tst));
        }
        if latitude.abs() < UNSAFE_LATITUDE {
            return None;
        }
        let sign = if latitude > 0.0 { 1.0 } else { -1.0 };
        latitude -= sign * LATITUDE_VARIATION_STEP;
    }
}
