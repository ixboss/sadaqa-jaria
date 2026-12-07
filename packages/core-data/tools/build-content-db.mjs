#!/usr/bin/env node
// build-content-db.mjs — immutable read-only content.db builder (Phase 1 Slice 1.4)
// Strictly uses crates/core/sql/content_schema.sql + packages/core-data/seed/*.json.
// Zero user tables; 7 canonical Hisnul Muslim athkar_groups; FTS5 pre-normalized;
// PRAGMA journal_mode=DELETE; VACUUM; meta.sha256.
import { DatabaseSync } from 'node:sqlite';
import { readFileSync, readdirSync, mkdirSync, rmSync, existsSync } from 'node:fs';
import { join, dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { createHash } from 'node:crypto';
import { normalizeArabic } from '../engines/search.js';

const HERE = dirname(fileURLToPath(import.meta.url));
const REPO_ROOT = resolve(HERE, '..', '..', '..');
const DEFAULT_SEED_DIR = join(HERE, '..', 'seed');
const DEFAULT_OUT_PATH = join(REPO_ROOT, 'apps', 'ios-native', 'Resources', 'content.db');
const DEFAULT_SCHEMA_PATH = join(REPO_ROOT, 'crates', 'core', 'sql', 'content_schema.sql');

const ARABIC_RE = /[\u0600-\u06FF]/;
const KIND_MAP = { 'surah-header': 'surah_name', basmala: 'bismillah', text: 'text', blank: 'blank' };
const REVELATION_MAP = { meccan: 'makkah', medinan: 'madinah', makkah: 'makkah', madinah: 'madinah' };
const PRESEED_CITIES = new Set([
  'Makkah', 'Medina', 'Jerusalem', 'Cairo', 'Riyadh', 'Dubai',
  'Kuwait City', 'London', 'Istanbul', 'Amman', 'Doha',
]);

export const ATHKAR_GROUPS = Object.freeze([
  { group_id: 'morning_evening', name_ar: 'أذكار الصباح والمساء', name_en: 'Morning & Evening', icon: 'sun', sort_order: 1 },
  { group_id: 'prayer_mosque', name_ar: 'الصلاة والمسجد', name_en: 'Prayer & Mosque', icon: 'mosque', sort_order: 2 },
  { group_id: 'sleep_waking', name_ar: 'النوم والاستيقاظ', name_en: 'Sleep & Waking', icon: 'moon', sort_order: 3 },
  { group_id: 'daily_home', name_ar: 'الحياة اليومية والمنزل', name_en: 'Daily Life & Home', icon: 'home', sort_order: 4 },
  { group_id: 'distress_ruqyah', name_ar: 'الكرب والرقية', name_en: 'Distress & Ruqyah', icon: 'shield', sort_order: 5 },
  { group_id: 'travel_weather', name_ar: 'السفر والمطر', name_en: 'Travel & Weather', icon: 'compass', sort_order: 6 },
  { group_id: 'praise_istighfar', name_ar: 'التسبيح والاستغفار', name_en: 'Praise & Istighfar', icon: 'sparkles', sort_order: 7 },
]);

export const DEFAULT_RECITERS = Object.freeze([
  { reciter_id: 'alafasy', name_ar: 'مشاري راشد العفاسي', name_en: 'Mishary Rashid Alafasy', style: 'murattal', word_segments_available: 0, manifest_version: '1' },
  { reciter_id: 'husary', name_ar: 'محمود خليل الحصري', name_en: 'Mahmoud Khalil Al-Husary', style: 'murattal', word_segments_available: 0, manifest_version: '1' },
  { reciter_id: 'minshawi', name_ar: 'محمد صديق المنشاوي', name_en: 'Muhammad Siddiq Al-Minshawi', style: 'mujawwad', word_segments_available: 0, manifest_version: '1' },
]);

const GROUP_RULES = [
  ['morning_evening', /صباح|(?:^|\s)(?:ال)?مسا(?:\s|$)/],
  ['sleep_waking', /نوم|استيقاظ|تقلب|فزع|رويا|حلم|منام/],
  ['prayer_mosque', /صلاه|صلا|مسجد|اذان|وضو|ركوع|سجود|تشهد|وتر|استخاره|قنوت|بعد السلام|تلاوه|جلسه بين السجدتين/],
  ['travel_weather', /سفر|مسافر|مقيم|ركوب|دابه|مطر|غيث|ريح|رعد|هلال|قريه|بلده|نزول منزل/],
  ['distress_ruqyah', /كرب|هم|حزن|مرض|مريض|رقيه|عين|شيطان|وسوسه|خوف|عدو|سلطان|دين|مصيبه|ميت|جنازه|قبر|مقابر|غضب|صعب|ابتلاء|فزع/],
  ['daily_home', /منزل|بيت|طعام|اكل|شرب|لبس|ثوب|خلاء|دخول|خروج|زواج|متزوج|ضيف|عطس|صائم|افطار|مجلس|سوق|معروف|تهنئه|مولود|ديك|حمار|كلاب/],
  ['praise_istighfar', /تسبيح|استغفار|توبه|تحميد|تهليل|تكبير|صلاه علي النبي|دعاء|ثناء|حج|عمره|عرفه|مشعر|جمرات/],
];

const SOLAR_RULES = [
  [/صباح/, 'fajr'],
  [/(?:^|\s)(?:ال)?مسا(?:\s|$)/, 'asr'],
  [/نوم/, 'night'],
  [/بعد السلام/, 'after_prayer'],
];

const stripDiacriticsAscii = (s) => s.normalize('NFD').replace(/[\u0300-\u036f]/g, '').replace(/[^\x20-\x7E]/g, '');
const sha256Hex = (data) => createHash('sha256').update(data).digest('hex');
const fail = (msg) => { throw new Error(`CONTENT DB INVARIANT: ${msg}`); };

/** Deterministically map any Hisnul Muslim chapter title to one of the 7 canonical groups. */
export function classifyAthkarGroup(titleAr) {
  const norm = normalizeArabic(String(titleAr ?? ''));
  for (const [groupId, re] of GROUP_RULES) {
    if (re.test(norm)) return groupId;
  }
  return 'praise_istighfar';
}

function validatePages(pagesData, strictFullCorpus) {
  if (strictFullCorpus && pagesData.length !== 604) {
    fail(`expected 604 mushaf pages, got ${pagesData.length}`);
  }
  const headerPageBySurah = new Map();
  for (const { p, page } of pagesData) {
    if (page.page !== p) fail(`page entry declares ${page.page} instead of ${p}`);
    if (!Array.isArray(page.lines) || page.lines.length < 1 || page.lines.length > 15) {
      fail(`page ${p} has ${page.lines?.length ?? 0} lines (allowed 1..15)`);
    }
    let lastLine = 0;
    for (const ln of page.lines) {
      if (ln.line <= lastLine || ln.line > 15) fail(`page ${p}: non-monotonic line ${ln.line}`);
      if (!KIND_MAP[ln.type]) fail(`page ${p} line ${ln.line}: unknown type '${ln.type}'`);
      if (ln.type === 'surah-header' && ln.surah) {
        const n = Number(ln.surah);
        if (!headerPageBySurah.has(n)) headerPageBySurah.set(n, p);
      }
      lastLine = ln.line;
    }
  }
  return headerPageBySurah;
}

function insertQuranAndMushaf(db, { uthmani, simple, pagesData, muyassar, enTranslation, strictFullCorpus }) {
  if (strictFullCorpus) {
    if (uthmani.surahs?.length !== 114 || simple.surahs?.length !== 114) fail('quran editions must have 114 surahs');
    const total = uthmani.surahs.reduce((n, s) => n + s.ayahs.length, 0);
    if (total !== 6236) fail(`expected 6236 ayahs, got ${total}`);
    if (muyassar.length !== 114) fail('muyassar must have 114 surah arrays');
  }

  const headerPageBySurah = validatePages(pagesData, strictFullCorpus);
  if (strictFullCorpus && headerPageBySurah.size !== 114) {
    fail(`layout has ${headerPageBySurah.size} surah headers (expected 114)`);
  }

  const insBarePage = db.prepare(`INSERT INTO mushaf_pages (page_number, line_count) VALUES (?, 15)`);
  for (const { p } of pagesData) insBarePage.run(p);

  const insSurah = db.prepare(`INSERT INTO surahs (number, name_ar, name_en, name_translit, revelation_type, ayah_count, start_page, bismillah_rendered, order_of_revelation) VALUES (?, ?, ?, ?, ?, ?, ?, ?, NULL)`);
  for (const s of uthmani.surahs) {
    const startPage = headerPageBySurah.get(s.number) ?? s.ayahs[0]?.page;
    if (!startPage) fail(`no start page for surah ${s.number}`);
    const rev = REVELATION_MAP[String(s.revelationType).toLowerCase()];
    if (!rev) fail(`unknown revelationType '${s.revelationType}' for surah ${s.number}`);
    insSurah.run(s.number, s.name, s.englishName, stripDiacriticsAscii(s.englishName).trim(), rev, s.ayahs.length, startPage, s.number === 1 || s.number === 9 ? 0 : 1);
  }

  const simpleIndex = new Map();
  for (const s of simple.surahs) {
    for (const a of s.ayahs) simpleIndex.set(`${s.number}:${a.numberInSurah}`, a.text);
  }

  const insAyah = db.prepare(`
    INSERT INTO ayahs (ayah_number, surah, number_in_surah, page, juz, hizb_quarter, text_uthmani, text_imlaei, sajdah)
    VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
  `);
  const ayahMeta = new Map();
  let ayahNumber = 0;
  for (const s of uthmani.surahs) {
    for (const a of s.ayahs) {
      ayahNumber++;
      const imlaei = simpleIndex.get(`${s.number}:${a.numberInSurah}`);
      if (imlaei === undefined) fail(`missing imlaei text for ${s.number}:${a.numberInSurah}`);
      if (a.page < 1 || a.page > 604) fail(`ayah ${s.number}:${a.numberInSurah} invalid page ${a.page}`);
      const sajdah = a.sajda === false || a.sajda == null ? 'none' : (a.sajda.recommended ? 'recommended' : 'obligatory');
      insAyah.run(ayahNumber, s.number, a.numberInSurah, a.page, a.juz, a.hizbQuarter, a.text, imlaei, sajdah);
      ayahMeta.set(`${s.number}:${a.numberInSurah}`, { global: ayahNumber, page: a.page, juz: a.juz, hizb: a.hizbQuarter });
    }
  }

  const updPage = db.prepare(`UPDATE mushaf_pages SET juz_start = ?, hizb_start = ?, surah_start = ?, ayah_start = ? WHERE page_number = ?`);
  const insLine = db.prepare(`INSERT INTO mushaf_lines (page_number, line_number, kind, ayah_number, surah, text_ar, glyphs_qpc) VALUES (?, ?, ?, ?, ?, ?, ?)`);
  const insWord = db.prepare(`
    INSERT INTO mushaf_words (surah, ayah_number, word_seq, page_number, line_number, line_position, x, y, width, height, text_uthmani, glyphs_qpc)
    VALUES (?, ?, ?, ?, ?, ?, NULL, NULL, NULL, NULL, ?, ?)
  `);

  let wordCount = 0;
  for (const { p, page } of pagesData) {
    let surahStart = null, ayahStart = null, openerMeta = null;
    for (const ln of page.lines) {
      const kind = KIND_MAP[ln.type];
      const words = ln.words ?? [];
      let firstStartsAyah = null;
      for (let w = 0; w < words.length; w++) {
        const loc = words[w].location;
        if (!loc) continue;
        const [sStr, aStr, wStr] = loc.split(':');
        const meta = ayahMeta.get(`${Number(sStr)}:${Number(aStr)}`);
        if (!meta) fail(`page ${p} line ${ln.line} word ${loc}: unknown ayah`);
        const seq = Number(wStr);
        if (seq === 1 && firstStartsAyah === null) firstStartsAyah = meta;
        const glyphs = words[w].qpcV1;
        if (typeof glyphs !== 'string' || glyphs.length === 0) fail(`page ${p} line ${ln.line} word ${loc}: missing qpcV1`);
        insWord.run(Number(sStr), meta.global, seq, p, ln.line, w + 1, words[w].word, glyphs);
        wordCount++;
      }
      const ayahNumCol = kind === 'text' && firstStartsAyah ? firstStartsAyah.global : null;
      const surahCol = kind === 'surah_name' ? Number(ln.surah) : null;
      insLine.run(p, ln.line, kind, ayahNumCol, surahCol, ln.text ?? null, ln.qpcV1 ?? null);
      if (firstStartsAyah && ayahStart === null) { ayahStart = firstStartsAyah.global; openerMeta = firstStartsAyah; }
      if (kind === 'surah_name' && surahStart === null) surahStart = surahCol;
    }
    updPage.run(openerMeta?.juz ?? null, openerMeta?.hizb ?? null, surahStart, ayahStart, p);
  }

  db.prepare(`
    INSERT INTO tafsir_books (book_id, name_ar, name_en, author, bundled, version)
    VALUES ('muyassar', 'التفسير الميسر', 'At-Tafsir Al-Muyassar', 'مجموع من علماء وجّهتهم رئاسة إدارة البحوث العلمية والإفتاء بالسعودية', 1, '1')
  `).run();
  const insTafsir = db.prepare(`INSERT INTO tafsirs (book_id, ayah_number, body) VALUES ('muyassar', ?, ?)`);
  for (let s = 0; s < uthmani.surahs.length; s++) {
    const surah = uthmani.surahs[s];
    const entries = muyassar[s];
    if (!Array.isArray(entries) || entries.length !== surah.ayahs.length) {
      fail(`muyassar surah ${surah.number}: ${entries?.length ?? 0} entries vs ${surah.ayahs.length} ayahs`);
    }
    for (let a = 0; a < surah.ayahs.length; a++) {
      const meta = ayahMeta.get(`${surah.number}:${surah.ayahs[a].numberInSurah}`);
      insTafsir.run(meta.global, entries[a]);
    }
  }

  let translationCount = 0;
  if (enTranslation?.surahs) {
    if (strictFullCorpus && enTranslation.surahs.length !== 114) {
      fail(`enTranslation must have 114 surahs, got ${enTranslation.surahs.length}`);
    }
    db.prepare(`
      INSERT INTO translation_books (book_id, name_ar, name_en, language, bundled, version)
      VALUES ('en_sahih', 'صحيح إنترناشيونال', 'Saheeh International', 'en', 1, '1')
    `).run();
    const insTr = db.prepare(`INSERT INTO translations (book_id, ayah_number, body) VALUES ('en_sahih', ?, ?)`);
    for (const s of enTranslation.surahs) {
      for (const a of s.ayahs) {
        const meta = ayahMeta.get(`${s.number}:${a.numberInSurah}`);
        if (!meta) fail(`enTranslation unknown ayah ${s.number}:${a.numberInSurah}`);
        insTr.run(meta.global, a.text);
        translationCount++;
      }
    }
  }

  return { ayahCount: ayahNumber, wordCount, translationCount };
}

function insertAthkar(db, hisn) {
  db.exec(`DELETE FROM athkar_groups;`);
  const insGroup = db.prepare(`INSERT INTO athkar_groups (group_id, name_ar, name_en, icon, sort_order) VALUES (?, ?, ?, ?, ?)`);
  for (const g of ATHKAR_GROUPS) insGroup.run(g.group_id, g.name_ar, g.name_en, g.icon, g.sort_order);

  const insCat = db.prepare(`
    INSERT INTO athkar_categories (category_id, group_id, name_ar, name_en, icon, sort_order, solar_window)
    VALUES (?, ?, ?, NULL, 'dhikr', ?, ?)
  `);
  const insItem = db.prepare(`
    INSERT INTO athkar_items (item_id, category_id, sort_order, text_ar, count_target, source_ar, grade, fadl_ar, audio_key)
    VALUES (?, ?, ?, ?, ?, ?, NULL, NULL, NULL)
  `);

  let catCount = 0, itemCount = 0;
  for (const [title, chapter] of Object.entries(hisn)) {
    catCount++;
    const catId = `cat-${catCount}`;
    const norm = normalizeArabic(title);
    const groupId = classifyAthkarGroup(title);
    const solar = (SOLAR_RULES.find(([re]) => re.test(norm)) ?? [null, null])[1];
    insCat.run(catId, groupId, title, catCount, solar);
    if (!Array.isArray(chapter.Adhkar) || chapter.Adhkar.length === 0) fail(`hisn category '${title}' has no Adhkar`);
    chapter.Adhkar.forEach((item, j) => {
      itemCount++;
      insItem.run(`${catId}-${j + 1}`, catId, j, item.Text, Number(item.Count) || 0, item.Reference ?? null);
    });
  }
  return { catCount, itemCount };
}

function insertCitiesAndReciters(db, citiesRaw, reciters) {
  const insCity = db.prepare(`INSERT INTO cities (city_id, name_ar, name_en, country_ar, country_en, lat, lng, elevation, timezone, population, is_preseed) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)`);
  const insFtsCity = db.prepare(`INSERT INTO fts_cities (rowid, name_norm, country_norm) VALUES (?, ?, ?)`);
  for (const r of citiesRaw) {
    const arabicAlt = (r.alternate_names ?? []).find((n) => ARABIC_RE.test(n));
    const country = r.cou_name_en ?? r.country_code ?? '—';
    const rowId = insCity.run(
      r.geoname_id, arabicAlt ?? r.name, r.name, country, country,
      r.coordinates.lat, r.coordinates.lon, r.elevation ?? 0,
      r.timezone, r.population ?? 0, PRESEED_CITIES.has(r.name) ? 1 : 0,
    ).lastInsertRowid;
    insFtsCity.run(rowId, normalizeArabic(arabicAlt ?? r.name), normalizeArabic(country));
  }

  const insReciter = db.prepare(`INSERT INTO reciters (reciter_id, name_ar, name_en, style, word_segments_available, manifest_version) VALUES (?, ?, ?, ?, ?, ?)`);
  for (const rec of reciters) {
    insReciter.run(rec.reciter_id, rec.name_ar, rec.name_en, rec.style ?? 'murattal', rec.word_segments_available ?? 0, rec.manifest_version ?? '1');
  }
}

function assertNoUserTables(db) {
  const tables = db.prepare(`SELECT name FROM sqlite_master WHERE type = 'table'`).all().map((r) => r.name);
  const forbidden = tables.filter((t) => t.startsWith('user_') || ['bookmarks', 'reading_progress', 'salah_log', 'exemption_ranges', 'khatmah', 'settings'].includes(t));
  if (forbidden.length > 0) fail(`user tables must not exist in content.db: ${forbidden.join(', ')}`);
}

/**
 * Build an immutable RO content.db from in-memory fixtures (reusable for tests and CLI).
 */
export function buildContentDbFromFixtures({
  outPath = DEFAULT_OUT_PATH,
  schemaPath = DEFAULT_SCHEMA_PATH,
  fixtures,
  strictFullCorpus = false,
}) {
  if (!fixtures) fail('fixtures object is required');
  const { uthmani, simple, pagesData, muyassar, enTranslation, hisn, cities, reciters = DEFAULT_RECITERS, manifest } = fixtures;

  mkdirSync(dirname(outPath), { recursive: true });
  for (const f of [outPath, `${outPath}-journal`, `${outPath}-wal`, `${outPath}-shm`]) {
    rmSync(f, { force: true });
  }

  const db = new DatabaseSync(outPath);
  db.exec('PRAGMA foreign_keys = ON;');
  db.exec('BEGIN');
  db.exec(readFileSync(schemaPath, 'utf8'));

  const quranStats = insertQuranAndMushaf(db, { uthmani, simple, pagesData, muyassar, enTranslation, strictFullCorpus });
  const athkarStats = insertAthkar(db, hisn);
  insertCitiesAndReciters(db, cities, reciters);

  const insFtsAyah = db.prepare(`INSERT INTO fts_ayahs (rowid, text_norm) VALUES (?, ?)`);
  for (const a of db.prepare(`SELECT ayah_number, text_imlaei FROM ayahs`).all()) {
    insFtsAyah.run(a.ayah_number, normalizeArabic(a.text_imlaei));
  }
  const insFtsAthkar = db.prepare(`INSERT INTO fts_athkar (rowid, text_norm) VALUES (?, ?)`);
  for (const a of db.prepare(`SELECT rowid, text_ar FROM athkar_items`).all()) {
    insFtsAthkar.run(a.rowid, normalizeArabic(a.text_ar));
  }

  assertNoUserTables(db);

  const digestSource = manifest?.artifacts
    ? JSON.stringify(manifest.artifacts.map((a) => `${a.name}:${a.sha256}`))
    : JSON.stringify({ quranStats, athkarStats, cities: cities.length, reciters: reciters.length, groups: ATHKAR_GROUPS.map((g) => g.group_id) });
  const contentSha256 = sha256Hex(digestSource);

  const insMeta = db.prepare(`INSERT INTO meta (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value`);
  for (const [k, v] of [
    ['schema_version', '1'],
    ['format', 'sadaqa-content-db-v1'],
    ['created_at', String(Date.now())],
    ['sha256', contentSha256],
    ['athkar_groups_count', String(ATHKAR_GROUPS.length)],
  ]) {
    insMeta.run(k, v);
  }

  db.exec('COMMIT');
  db.exec('PRAGMA journal_mode = DELETE;');
  db.exec('VACUUM;');
  db.close();

  return { outPath, sha256: contentSha256, ...quranStats, ...athkarStats, cityCount: cities.length, reciterCount: reciters.length };
}

export function buildContentDbFromSeeds({
  seedDir = DEFAULT_SEED_DIR,
  outPath = DEFAULT_OUT_PATH,
  schemaPath = DEFAULT_SCHEMA_PATH,
} = {}) {
  const manifest = JSON.parse(readFileSync(join(seedDir, 'manifest.json'), 'utf8'));
  const uthmani = JSON.parse(readFileSync(join(seedDir, 'quran-uthmani.json'), 'utf8')).data;
  const simple = JSON.parse(readFileSync(join(seedDir, 'quran-simple.json'), 'utf8')).data;
  const muyassar = JSON.parse(readFileSync(join(seedDir, 'tafsir-ar.muyassar.json'), 'utf8')).tafsir;
  const enPath = join(seedDir, 'quran-en-sahih.json');
  const enTranslation = existsSync(enPath) ? JSON.parse(readFileSync(enPath, 'utf8')).data : null;
  const hisn = JSON.parse(readFileSync(join(seedDir, 'hisn.json'), 'utf8'));
  const cities = JSON.parse(readFileSync(join(seedDir, 'cities.json'), 'utf8')).rows;
  const mushafDir = join(seedDir, 'mushaf-qpc1');
  const pageFiles = readdirSync(mushafDir).filter((f) => f.endsWith('.json')).sort();
  const pagesData = pageFiles.map((f, i) => ({
    p: i + 1,
    page: JSON.parse(readFileSync(join(mushafDir, f), 'utf8')),
  }));

  return buildContentDbFromFixtures({
    outPath,
    schemaPath,
    strictFullCorpus: true,
    fixtures: { uthmani, simple, pagesData, muyassar, enTranslation, hisn, cities, manifest },
  });
}

const isMain = process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url);
if (isMain) {
  const outIdx = process.argv.indexOf('--out');
  const outPath = outIdx >= 0 && process.argv[outIdx + 1] ? resolve(process.argv[outIdx + 1]) : DEFAULT_OUT_PATH;
  const res = buildContentDbFromSeeds({ outPath });
  console.log(`OK → ${res.outPath} (ayahs=${res.ayahCount}, words=${res.wordCount}, en=${res.translationCount}, athkar=${res.itemCount}, cities=${res.cityCount}, sha256=${res.sha256.slice(0, 12)}…)`);
}
