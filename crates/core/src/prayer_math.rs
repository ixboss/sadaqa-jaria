//! Pure-Rust port of Batoul Apps Adhan v4.4.6 astronomical & solar coordinates math.

use crate::prayer_types::Coordinates;
use chrono::{Datelike, NaiveDate};

#[inline]
pub(crate) fn deg_to_rad(deg: f64) -> f64 {
    deg * std::f64::consts::PI / 180.0
}

#[inline]
pub(crate) fn rad_to_deg(rad: f64) -> f64 {
    rad * 180.0 / std::f64::consts::PI
}

#[inline]
pub(crate) fn normalize_to_scale(num: f64, max: f64) -> f64 {
    num - max * (num / max).floor()
}

#[inline]
pub(crate) fn unwind_angle(angle: f64) -> f64 {
    normalize_to_scale(angle, 360.0)
}

#[inline]
pub(crate) fn js_round(x: f64) -> f64 {
    (x + 0.5).floor()
}

#[inline]
pub(crate) fn quadrant_shift_angle(angle: f64) -> f64 {
    if (-180.0..=180.0).contains(&angle) {
        return angle;
    }
    angle - 360.0 * js_round(angle / 360.0)
}

#[inline]
pub(crate) fn is_leap_year(year: i32) -> bool {
    (year % 4 == 0) && (year % 100 != 0 || year % 400 == 0)
}

pub(crate) fn day_of_year(date: NaiveDate) -> i32 {
    date.ordinal() as i32
}

pub(crate) fn julian_day(year: i32, month: u32, day: u32, hours: f64) -> f64 {
    let y = if month > 2 { year } else { year - 1 } as f64;
    let m = if month > 2 { month } else { month + 12 } as f64;
    let d = day as f64 + hours / 24.0;
    let a = (y / 100.0).trunc();
    let b = (2.0 - a + (a / 4.0).trunc()).trunc();
    let i0 = (365.25 * (y + 4716.0)).trunc();
    let i1 = (30.6001 * (m + 1.0)).trunc();
    i0 + i1 + d + b - 1524.5
}

#[inline]
fn julian_century(jd: f64) -> f64 {
    (jd - 2_451_545.0) / 36_525.0
}

fn mean_solar_longitude(t: f64) -> f64 {
    unwind_angle(280.4664567 + 36000.76983 * t + 0.0003032 * t * t)
}

fn mean_lunar_longitude(t: f64) -> f64 {
    unwind_angle(218.3165 + 481267.8813 * t)
}

fn ascending_lunar_node_longitude(t: f64) -> f64 {
    unwind_angle(125.04452 - 1934.136261 * t + 0.0020708 * t * t + (t * t * t) / 450_000.0)
}

fn mean_solar_anomaly(t: f64) -> f64 {
    unwind_angle(357.52911 + 35999.05029 * t - 0.0001537 * t * t)
}

fn solar_equation_of_the_center(t: f64, mean_anomaly: f64) -> f64 {
    let mrad = deg_to_rad(mean_anomaly);
    let term1 = (1.914602 - 0.004817 * t - 0.000014 * t * t) * mrad.sin();
    let term2 = (0.019993 - 0.000101 * t) * (2.0 * mrad).sin();
    let term3 = 0.000289 * (3.0 * mrad).sin();
    term1 + term2 + term3
}

fn apparent_solar_longitude(t: f64, mean_longitude: f64) -> f64 {
    let longitude = mean_longitude + solar_equation_of_the_center(t, mean_solar_anomaly(t));
    let omega = 125.04 - 1934.136 * t;
    unwind_angle(longitude - 0.00569 - 0.00478 * deg_to_rad(omega).sin())
}

fn mean_obliquity_of_the_ecliptic(t: f64) -> f64 {
    23.439291 - 0.013004167 * t - 0.0000001639 * t * t + 0.0000005036 * t * t * t
}

fn apparent_obliquity_of_the_ecliptic(t: f64, eps0: f64) -> f64 {
    let o = 125.04 - 1934.136 * t;
    eps0 + 0.00256 * deg_to_rad(o).cos()
}

fn mean_sidereal_time(t: f64) -> f64 {
    let jd = t * 36_525.0 + 2_451_545.0;
    let theta = 280.46061837 + 360.98564736629 * (jd - 2_451_545.0) + 0.000387933 * t * t
        - (t * t * t) / 38_710_000.0;
    unwind_angle(theta)
}

fn nutation_in_longitude(l0: f64, lp: f64, omega: f64) -> f64 {
    let term1 = -17.2 / 3600.0 * deg_to_rad(omega).sin();
    let term2 = 1.32 / 3600.0 * (2.0 * deg_to_rad(l0)).sin();
    let term3 = 0.23 / 3600.0 * (2.0 * deg_to_rad(lp)).sin();
    let term4 = 0.21 / 3600.0 * (2.0 * deg_to_rad(omega)).sin();
    term1 - term2 - term3 + term4
}

fn nutation_in_obliquity(l0: f64, lp: f64, omega: f64) -> f64 {
    let term1 = 9.2 / 3600.0 * deg_to_rad(omega).cos();
    let term2 = 0.57 / 3600.0 * (2.0 * deg_to_rad(l0)).cos();
    let term3 = 0.1 / 3600.0 * (2.0 * deg_to_rad(lp)).cos();
    let term4 = 0.09 / 3600.0 * (2.0 * deg_to_rad(omega)).cos();
    term1 + term2 + term3 - term4
}

fn altitude_of_celestial_body(lat: f64, decl: f64, hour_angle: f64) -> f64 {
    let term1 = deg_to_rad(lat).sin() * deg_to_rad(decl).sin();
    let term2 = deg_to_rad(lat).cos() * deg_to_rad(decl).cos() * deg_to_rad(hour_angle).cos();
    rad_to_deg((term1 + term2).asin())
}

fn interpolate(y2: f64, y1: f64, y3: f64, n: f64) -> f64 {
    let a = y2 - y1;
    let b = y3 - y2;
    let c = b - a;
    y2 + n / 2.0 * (a + b + n * c)
}

fn interpolate_angles(y2: f64, y1: f64, y3: f64, n: f64) -> f64 {
    let a = unwind_angle(y2 - y1);
    let b = unwind_angle(y3 - y2);
    let c = b - a;
    y2 + n / 2.0 * (a + b + n * c)
}

fn approximate_transit(longitude: f64, sidereal_time: f64, right_ascension: f64) -> f64 {
    let lw = -longitude;
    let m0 = normalize_to_scale((right_ascension + lw - sidereal_time) / 360.0, 1.0);
    let expected = normalize_to_scale((12.0 - longitude / 15.0) / 24.0, 1.0);
    if m0 - expected > 0.5 {
        m0 - 1.0
    } else if expected - m0 > 0.5 {
        m0 + 1.0
    } else {
        m0
    }
}

fn corrected_transit(
    m0: f64,
    longitude: f64,
    theta0: f64,
    a2: f64,
    a1: f64,
    a3: f64,
) -> f64 {
    let lw = -longitude;
    let theta = unwind_angle(theta0 + 360.985647 * m0);
    let a = unwind_angle(interpolate_angles(a2, a1, a3, m0));
    let h = quadrant_shift_angle(theta - lw - a);
    let dm = h / -360.0;
    (m0 + dm) * 24.0
}

#[allow(clippy::too_many_arguments)]
fn corrected_hour_angle(
    m0: f64,
    h0: f64,
    coords: Coordinates,
    after_transit: bool,
    theta0: f64,
    a2: f64,
    a1: f64,
    a3: f64,
    d2: f64,
    d1: f64,
    d3: f64,
) -> f64 {
    let lw = -coords.lng;
    let term1 = deg_to_rad(h0).sin() - deg_to_rad(coords.lat).sin() * deg_to_rad(d2).sin();
    let term2 = deg_to_rad(coords.lat).cos() * deg_to_rad(d2).cos();
    let h0_deg = rad_to_deg((term1 / term2).acos());
    let m = if after_transit {
        m0 + h0_deg / 360.0
    } else {
        m0 - h0_deg / 360.0
    };
    let theta = unwind_angle(theta0 + 360.985647 * m);
    let a = unwind_angle(interpolate_angles(a2, a1, a3, m));
    let delta = interpolate(d2, d1, d3, m);
    let h = theta - lw - a;
    let alt = altitude_of_celestial_body(coords.lat, delta, h);
    let term3 = alt - h0;
    let term4 =
        360.0 * deg_to_rad(delta).cos() * deg_to_rad(coords.lat).cos() * deg_to_rad(h).sin();
    let dm = term3 / term4;
    (m + dm) * 24.0
}

#[derive(Debug, Clone, Copy)]
pub(crate) struct SolarCoordinates {
    pub declination: f64,
    pub right_ascension: f64,
    pub apparent_sidereal_time: f64,
}

impl SolarCoordinates {
    pub(crate) fn new(jd: f64) -> Self {
        let t = julian_century(jd);
        let l0 = mean_solar_longitude(t);
        let lp = mean_lunar_longitude(t);
        let omega = ascending_lunar_node_longitude(t);
        let lambda = deg_to_rad(apparent_solar_longitude(t, l0));
        let theta0 = mean_sidereal_time(t);
        let d_psi = nutation_in_longitude(l0, lp, omega);
        let d_eps = nutation_in_obliquity(l0, lp, omega);
        let eps0 = mean_obliquity_of_the_ecliptic(t);
        let eps_app = deg_to_rad(apparent_obliquity_of_the_ecliptic(t, eps0));

        let declination = rad_to_deg((eps_app.sin() * lambda.sin()).asin());
        let right_ascension =
            unwind_angle(rad_to_deg((eps_app.cos() * lambda.sin()).atan2(lambda.cos())));
        let apparent_sidereal_time = theta0 + d_psi * 3600.0 * deg_to_rad(eps0 + d_eps).cos() / 3600.0;

        Self {
            declination,
            right_ascension,
            apparent_sidereal_time,
        }
    }
}

#[derive(Debug, Clone, Copy)]
pub(crate) struct SolarTime {
    pub observer: Coordinates,
    pub solar: SolarCoordinates,
    pub prev_solar: SolarCoordinates,
    pub next_solar: SolarCoordinates,
    pub approx_transit: f64,
    pub transit: f64,
    pub sunrise: f64,
    pub sunset: f64,
}

impl SolarTime {
    pub(crate) fn new(date: NaiveDate, coords: Coordinates) -> Self {
        let jd = julian_day(date.year(), date.month(), date.day(), 0.0);
        let solar = SolarCoordinates::new(jd);
        let prev_solar = SolarCoordinates::new(jd - 1.0);
        let next_solar = SolarCoordinates::new(jd + 1.0);
        let m0 = approximate_transit(
            coords.lng,
            solar.apparent_sidereal_time,
            solar.right_ascension,
        );
        let solar_altitude = -50.0 / 60.0;
        let transit = corrected_transit(
            m0,
            coords.lng,
            solar.apparent_sidereal_time,
            solar.right_ascension,
            prev_solar.right_ascension,
            next_solar.right_ascension,
        );
        let sunrise = corrected_hour_angle(
            m0,
            solar_altitude,
            coords,
            false,
            solar.apparent_sidereal_time,
            solar.right_ascension,
            prev_solar.right_ascension,
            next_solar.right_ascension,
            solar.declination,
            prev_solar.declination,
            next_solar.declination,
        );
        let sunset = corrected_hour_angle(
            m0,
            solar_altitude,
            coords,
            true,
            solar.apparent_sidereal_time,
            solar.right_ascension,
            prev_solar.right_ascension,
            next_solar.right_ascension,
            solar.declination,
            prev_solar.declination,
            next_solar.declination,
        );

        Self {
            observer: coords,
            solar,
            prev_solar,
            next_solar,
            approx_transit: m0,
            transit,
            sunrise,
            sunset,
        }
    }

    pub(crate) fn hour_angle(&self, angle: f64, after_transit: bool) -> f64 {
        corrected_hour_angle(
            self.approx_transit,
            angle,
            self.observer,
            after_transit,
            self.solar.apparent_sidereal_time,
            self.solar.right_ascension,
            self.prev_solar.right_ascension,
            self.next_solar.right_ascension,
            self.solar.declination,
            self.prev_solar.declination,
            self.next_solar.declination,
        )
    }

    pub(crate) fn afternoon(&self, shadow_length: f64) -> f64 {
        let tangent = (self.observer.lat - self.solar.declination).abs();
        let inverse = shadow_length + deg_to_rad(tangent).tan();
        let angle = rad_to_deg((1.0 / inverse).atan());
        self.hour_angle(angle, true)
    }

    pub(crate) fn is_valid(&self) -> bool {
        !self.sunrise.is_nan() && !self.sunset.is_nan()
    }
}
