#!/usr/bin/env node
// Generates crates/core/tests/fixtures/prayer_golden_50x365.json
// 50 diverse global cities (incl. high-latitude/polar) x 365 days of 2026
// using the vendored Batoul Apps adhan@4.4.6 reference.

import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  Coordinates,
  CalculationMethod,
  PrayerTimes,
  HighLatitudeRule,
  Madhab,
  PolarCircleResolution,
} from '../../../packages/core-data/vendor/adhan/Adhan.js';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const OUT_PATH = path.resolve(__dirname, '../tests/fixtures/prayer_golden_50x365.json');

const METHODS = {
  umm_al_qura: CalculationMethod.UmmAlQura,
  muslim_world_league: CalculationMethod.MuslimWorldLeague,
  egyptian: CalculationMethod.Egyptian,
  karachi: CalculationMethod.Karachi,
  moonsighting_committee: CalculationMethod.MoonsightingCommittee,
  north_america: CalculationMethod.NorthAmerica,
  dubai: CalculationMethod.Dubai,
  kuwait: CalculationMethod.Kuwait,
  qatar: CalculationMethod.Qatar,
  singapore: CalculationMethod.Singapore,
  tehran: CalculationMethod.Tehran,
  turkey: CalculationMethod.Turkey,
};

const MADHABS = { shafi: Madhab.Shafi, hanafi: Madhab.Hanafi };
const HLRS = {
  middle_of_the_night: HighLatitudeRule.MiddleOfTheNight,
  seventh_of_the_night: HighLatitudeRule.SeventhOfTheNight,
  twilight_angle: HighLatitudeRule.TwilightAngle,
};

const CITIES = [
  // Middle East (8)
  { id: 'makkah', lat: 21.4225, lng: 39.8262, tz: 'Asia/Riyadh', method: 'umm_al_qura', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'madinah', lat: 24.4672, lng: 39.6112, tz: 'Asia/Riyadh', method: 'umm_al_qura', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'riyadh', lat: 24.7136, lng: 46.6753, tz: 'Asia/Riyadh', method: 'umm_al_qura', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'jerusalem', lat: 31.7683, lng: 35.2137, tz: 'Asia/Jerusalem', method: 'muslim_world_league', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'dubai', lat: 25.2048, lng: 55.2708, tz: 'Asia/Dubai', method: 'dubai', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'kuwait', lat: 29.3759, lng: 47.9774, tz: 'Asia/Kuwait', method: 'kuwait', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'doha', lat: 25.2854, lng: 51.5310, tz: 'Asia/Qatar', method: 'qatar', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'tehran', lat: 35.6892, lng: 51.3890, tz: 'Asia/Tehran', method: 'tehran', madhab: 'shafi', hlr: 'middle_of_the_night' },
  // Africa (7)
  { id: 'cairo', lat: 30.0444, lng: 31.2357, tz: 'Africa/Cairo', method: 'egyptian', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'casablanca', lat: 33.5731, lng: -7.5898, tz: 'Africa/Casablanca', method: 'muslim_world_league', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'tunis', lat: 36.8065, lng: 10.1815, tz: 'Africa/Tunis', method: 'muslim_world_league', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'lagos', lat: 6.5244, lng: 3.3792, tz: 'Africa/Lagos', method: 'egyptian', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'nairobi', lat: -1.2921, lng: 36.8219, tz: 'Africa/Nairobi', method: 'egyptian', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'capetown', lat: -33.9249, lng: 18.4241, tz: 'Africa/Johannesburg', method: 'muslim_world_league', madhab: 'hanafi', hlr: 'middle_of_the_night' },
  { id: 'khartoum', lat: 15.5007, lng: 32.5599, tz: 'Africa/Khartoum', method: 'egyptian', madhab: 'shafi', hlr: 'middle_of_the_night' },
  // Asia (10)
  { id: 'istanbul', lat: 41.0082, lng: 28.9784, tz: 'Europe/Istanbul', method: 'turkey', madhab: 'hanafi', hlr: 'middle_of_the_night' },
  { id: 'karachi', lat: 24.8607, lng: 67.0011, tz: 'Asia/Karachi', method: 'karachi', madhab: 'hanafi', hlr: 'middle_of_the_night' },
  { id: 'lahore', lat: 31.5204, lng: 74.3587, tz: 'Asia/Karachi', method: 'karachi', madhab: 'hanafi', hlr: 'middle_of_the_night' },
  { id: 'delhi', lat: 28.6139, lng: 77.2090, tz: 'Asia/Kolkata', method: 'karachi', madhab: 'hanafi', hlr: 'middle_of_the_night' },
  { id: 'dhaka', lat: 23.8103, lng: 90.4125, tz: 'Asia/Dhaka', method: 'karachi', madhab: 'hanafi', hlr: 'middle_of_the_night' },
  { id: 'singapore', lat: 1.3521, lng: 103.8198, tz: 'Asia/Singapore', method: 'singapore', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'kuala_lumpur', lat: 3.1390, lng: 101.6869, tz: 'Asia/Kuala_Lumpur', method: 'singapore', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'jakarta', lat: -6.2088, lng: 106.8456, tz: 'Asia/Jakarta', method: 'singapore', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'tokyo', lat: 35.6762, lng: 139.6503, tz: 'Asia/Tokyo', method: 'muslim_world_league', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'seoul', lat: 37.5665, lng: 126.9780, tz: 'Asia/Seoul', method: 'muslim_world_league', madhab: 'shafi', hlr: 'twilight_angle' },
  // Europe & High-Latitude (11)
  { id: 'london', lat: 51.5074, lng: -0.1278, tz: 'Europe/London', method: 'moonsighting_committee', madhab: 'hanafi', hlr: 'seventh_of_the_night' },
  { id: 'paris', lat: 48.8566, lng: 2.3522, tz: 'Europe/Paris', method: 'muslim_world_league', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'berlin', lat: 52.5200, lng: 13.4050, tz: 'Europe/Berlin', method: 'muslim_world_league', madhab: 'hanafi', hlr: 'seventh_of_the_night' },
  { id: 'madrid', lat: 40.4168, lng: -3.7038, tz: 'Europe/Madrid', method: 'muslim_world_league', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'moscow', lat: 55.7558, lng: 37.6173, tz: 'Europe/Moscow', method: 'moonsighting_committee', madhab: 'hanafi', hlr: 'middle_of_the_night' },
  { id: 'stockholm', lat: 59.3293, lng: 18.0686, tz: 'Europe/Stockholm', method: 'muslim_world_league', madhab: 'shafi', hlr: 'seventh_of_the_night' },
  { id: 'oslo', lat: 59.9139, lng: 10.7522, tz: 'Europe/Oslo', method: 'muslim_world_league', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'helsinki', lat: 60.1699, lng: 24.9384, tz: 'Europe/Helsinki', method: 'muslim_world_league', madhab: 'shafi', hlr: 'twilight_angle' },
  { id: 'reykjavik', lat: 64.1466, lng: -21.9426, tz: 'Atlantic/Reykjavik', method: 'muslim_world_league', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'tromso', lat: 69.6492, lng: 18.9553, tz: 'Europe/Oslo', method: 'muslim_world_league', madhab: 'shafi', hlr: 'seventh_of_the_night' },
  { id: 'murmansk', lat: 68.9585, lng: 33.0827, tz: 'Europe/Moscow', method: 'muslim_world_league', madhab: 'hanafi', hlr: 'middle_of_the_night' },
  // North America (7)
  { id: 'newyork', lat: 40.7128, lng: -74.0060, tz: 'America/New_York', method: 'north_america', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'chicago', lat: 41.8781, lng: -87.6298, tz: 'America/Chicago', method: 'north_america', madhab: 'hanafi', hlr: 'middle_of_the_night' },
  { id: 'losangeles', lat: 34.0522, lng: -118.2437, tz: 'America/Los_Angeles', method: 'north_america', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'toronto', lat: 43.6532, lng: -79.3832, tz: 'America/Toronto', method: 'north_america', madhab: 'hanafi', hlr: 'twilight_angle' },
  { id: 'mexico_city', lat: 19.4326, lng: -99.1332, tz: 'America/Mexico_City', method: 'north_america', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'anchorage', lat: 61.2181, lng: -149.9003, tz: 'America/Anchorage', method: 'north_america', madhab: 'shafi', hlr: 'seventh_of_the_night' },
  { id: 'fairbanks', lat: 64.8378, lng: -147.7164, tz: 'America/Anchorage', method: 'moonsighting_committee', madhab: 'shafi', hlr: 'middle_of_the_night' },
  // South America (4)
  { id: 'sao_paulo', lat: -23.5505, lng: -46.6333, tz: 'America/Sao_Paulo', method: 'muslim_world_league', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'buenos_aires', lat: -34.6037, lng: -58.3816, tz: 'America/Argentina/Buenos_Aires', method: 'muslim_world_league', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'bogota', lat: 4.7110, lng: -74.0721, tz: 'America/Bogota', method: 'north_america', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'ushuaia', lat: -54.8019, lng: -68.3030, tz: 'America/Argentina/Ushuaia', method: 'muslim_world_league', madhab: 'shafi', hlr: 'seventh_of_the_night' },
  // Oceania (3)
  { id: 'sydney', lat: -33.8688, lng: 151.2093, tz: 'Australia/Sydney', method: 'muslim_world_league', madhab: 'shafi', hlr: 'middle_of_the_night' },
  { id: 'auckland', lat: -36.8485, lng: 174.7633, tz: 'Pacific/Auckland', method: 'muslim_world_league', madhab: 'shafi', hlr: 'twilight_angle' },
  { id: 'honolulu', lat: 21.3069, lng: -157.8583, tz: 'Pacific/Honolulu', method: 'north_america', madhab: 'shafi', hlr: 'middle_of_the_night' },
];

if (CITIES.length !== 50) throw new Error(`Expected 50 cities, got ${CITIES.length}`);

const YEAR = 2026;
const DAYS_IN_MONTH = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31];
const dates = [];
for (let m = 1; m <= 12; m++) {
  for (let d = 1; d <= DAYS_IN_MONTH[m - 1]; d++) {
    dates.push([YEAR, m, d]);
  }
}
if (dates.length !== 365) throw new Error(`Expected 365 days, got ${dates.length}`);

const outCities = CITIES.map((city) => {
  const coords = new Coordinates(city.lat, city.lng);
  const params = METHODS[city.method]();
  params.polarCircleResolution = PolarCircleResolution.AqrabBalad;
  params.madhab = MADHABS[city.madhab];
  params.highLatitudeRule = HLRS[city.hlr];

  const days = dates.map(([y, m, d]) => {
    const pt = new PrayerTimes(coords, new Date(y, m - 1, d, 12, 0, 0, 0), params);
    const vals = [pt.fajr, pt.sunrise, pt.dhuhr, pt.asr, pt.maghrib, pt.isha].map((dt) => {
      const ms = dt.getTime();
      if (!Number.isFinite(ms)) {
        throw new Error(`NaN prayer time for ${city.id} on ${y}-${m}-${d}`);
      }
      return Math.floor(Math.floor(ms / 1000) / 60);
    });
    return vals;
  });

  return {
    id: city.id,
    lat: city.lat,
    lng: city.lng,
    tz: city.tz,
    method: city.method,
    madhab: city.madhab,
    hlr: city.hlr,
    days,
  };
});

fs.mkdirSync(path.dirname(OUT_PATH), { recursive: true });
const payload = {
  meta: {
    source: 'adhan@4.4.6',
    year: YEAR,
    city_count: outCities.length,
    days_per_city: dates.length,
    total_vectors: outCities.length * dates.length,
    unit: 'utc_epoch_minutes',
    order: ['fajr', 'sunrise', 'dhuhr', 'asr', 'maghrib', 'isha'],
  },
  cities: outCities,
};
fs.writeFileSync(OUT_PATH, JSON.stringify(payload));
console.log(`Wrote ${OUT_PATH}: ${outCities.length} cities x ${dates.length} days = ${outCities.length * dates.length} vectors`);
