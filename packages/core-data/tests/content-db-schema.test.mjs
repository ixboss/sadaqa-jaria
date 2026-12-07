import { test } from 'node:test';
import assert from 'node:assert/strict';
import { DatabaseSync } from 'node:sqlite';
import { mkdtempSync, rmSync, existsSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join, dirname, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import {
  ATHKAR_GROUPS,
  classifyAthkarGroup,
  buildContentDbFromFixtures,
} from '../tools/build-content-db.mjs';
import { ftsQuery } from '../engines/search.js';

const HERE = dirname(fileURLToPath(import.meta.url));
const SCHEMA_PATH = resolve(HERE, '..', '..', '..', 'crates', 'core', 'sql', 'content_schema.sql');

function makeFixtures() {
  const uthmani = {
    surahs: [
      {
        number: 1,
        name: 'سُورَةُ ٱلْفَاتِحَةِ',
        englishName: 'Al-Faatiha',
        revelationType: 'Meccan',
        ayahs: [
          { numberInSurah: 1, page: 1, juz: 1, hizbQuarter: 1, text: 'بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ', sajda: false },
          { numberInSurah: 2, page: 1, juz: 1, hizbQuarter: 1, text: 'ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَـٰلَمِينَ', sajda: false },
          { numberInSurah: 3, page: 1, juz: 1, hizbQuarter: 1, text: 'ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ', sajda: false },
        ],
      },
    ],
  };

  const simple = {
    surahs: [
      {
        number: 1,
        ayahs: [
          { numberInSurah: 1, text: 'بسم الله الرحمن الرحيم' },
          { numberInSurah: 2, text: 'الحمد لله رب العالمين' },
          { numberInSurah: 3, text: 'الرحمن الرحيم' },
        ],
      },
    ],
  };

  const pagesData = [
    {
      p: 1,
      page: {
        page: 1,
        lines: [
          { line: 1, type: 'surah-header', surah: 1, text: 'سورة الفاتحة', qpcV1: 'QPC_HDR_1' },
          {
            line: 2,
            type: 'text',
            text: 'بِسْمِ ٱللَّهِ ٱلرَّحْمَـٰنِ ٱلرَّحِيمِ',
            qpcV1: 'QPC_L2',
            words: [
              { location: '1:1:1', word: 'بِسْمِ', qpcV1: 'W1' },
              { location: '1:1:2', word: 'ٱللَّهِ', qpcV1: 'W2' },
            ],
          },
        ],
      },
    },
  ];

  const muyassar = [
    ['أبتدئ قراءة القرآن باسم الله', 'الثناء على الله بصفاته', 'ذو الرحمة العامة والخاصة'],
  ];

  const hisn = {
    'أذكار الصباح والمساء': { Adhkar: [{ Text: 'أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ', Count: 1, Reference: 'مسلم' }] },
    'الأذكار بعد السلام من الصلاة': { Adhkar: [{ Text: 'أَسْتَغْفِرُ اللَّهَ ثَلَاثًا', Count: 3, Reference: 'مسلم' }] },
    'أذكار النوم': { Adhkar: [{ Text: 'بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا', Count: 1, Reference: 'البخاري' }] },
    'الدعاء قبل الطعام': { Adhkar: [{ Text: 'بِسْمِ اللَّهِ', Count: 1, Reference: 'أبو داود' }] },
    'دعاء الكرب': { Adhkar: [{ Text: 'لَا إِلَهَ إِلَّا اللَّهُ الْعَظِيمُ الْحَلِيمُ', Count: 1, Reference: 'متفق عليه' }] },
    'دعاء السفر': { Adhkar: [{ Text: 'اللَّهُ أَكْبَرُ سُبْحَانَ الَّذِي سَخَّرَ لَنَا هَذَا', Count: 1, Reference: 'مسلم' }] },
    'الاستغفار والتوبة': { Adhkar: [{ Text: 'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ', Count: 100, Reference: 'البخاري' }] },
  };

  const cities = [
    {
      geoname_id: 360630,
      name: 'Cairo',
      alternate_names: ['القاهرة', 'Al Qahirah'],
      cou_name_en: 'Egypt',
      coordinates: { lat: 30.0444, lon: 31.2357 },
      elevation: 23,
      timezone: 'Africa/Cairo',
      population: 9500000,
    },
    {
      geoname_id: 104515,
      name: 'Makkah',
      alternate_names: ['مكة المكرمة', 'Mecca'],
      cou_name_en: 'Saudi Arabia',
      coordinates: { lat: 21.4225, lon: 39.8262 },
      elevation: 277,
      timezone: 'Asia/Riyadh',
      population: 2000000,
    },
  ];

  return { uthmani, simple, pagesData, muyassar, hisn, cities };
}

test('buildContentDbFromFixtures produces valid RO content.db with 7 Hisnul Muslim groups, zero user tables, and working FTS5', () => {
  const dir = mkdtempSync(join(tmpdir(), 'sadaqa-content-db-'));
  const outPath = join(dir, 'content.db');

  try {
    const result = buildContentDbFromFixtures({
      outPath,
      schemaPath: SCHEMA_PATH,
      fixtures: makeFixtures(),
    });

    assert.match(result.sha256, /^[0-9a-f]{64}$/);
    assert.equal(result.ayahCount, 3);
    assert.equal(result.wordCount, 2);
    assert.equal(result.catCount, 7);
    assert.equal(result.itemCount, 7);
    assert.equal(result.cityCount, 2);
    assert.equal(result.reciterCount, 3);

    const db = new DatabaseSync(outPath, { readOnly: true });
    try {
      db.exec('PRAGMA query_only = ON;');
      const journalMode = db.prepare('PRAGMA journal_mode;').get().journal_mode;
      assert.equal(journalMode.toLowerCase(), 'delete');

      // Verify meta contract
      const meta = Object.fromEntries(db.prepare('SELECT key, value FROM meta').all().map((r) => [r.key, r.value]));
      assert.equal(meta.format, 'sadaqa-content-db-v1');
      assert.equal(meta.schema_version, '1');
      assert.equal(meta.sha256, result.sha256);

      // Verify zero user_* or user-state tables exist in content.db
      const tables = db.prepare(`SELECT name FROM sqlite_master WHERE type = 'table'`).all().map((r) => r.name);
      assert.equal(tables.filter((t) => t.startsWith('user_')).length, 0);
      for (const forbidden of ['bookmarks', 'reading_progress', 'salah_log', 'exemption_ranges', 'khatmah', 'settings']) {
        assert.ok(!tables.includes(forbidden), `unexpected user table ${forbidden} in content.db`);
      }

      // Verify all 7 canonical Hisnul Muslim athkar_groups exist in order
      const groups = db.prepare('SELECT group_id, name_ar, name_en, sort_order FROM athkar_groups ORDER BY sort_order').all();
      assert.equal(groups.length, 7);
      assert.deepEqual(
        groups.map((g) => g.name_en),
        ATHKAR_GROUPS.map((g) => g.name_en),
      );

      // Verify every athkar_categories row maps deterministically to a valid group_id across all 7 groups
      const mappedGroups = db.prepare('SELECT DISTINCT group_id FROM athkar_categories WHERE group_id IS NOT NULL').all().map((r) => r.group_id);
      assert.equal(mappedGroups.length, 7);
      const unmapped = db.prepare('SELECT COUNT(*) AS n FROM athkar_categories WHERE group_id IS NULL').get().n;
      assert.equal(unmapped, 0);

      // Verify FTS5 Arabic queries return expected rows
      const ayahHits = db.prepare(`
        SELECT a.surah, a.number_in_surah
        FROM fts_ayahs f JOIN ayahs a ON a.ayah_number = f.rowid
        WHERE fts_ayahs MATCH ?
      `).all(ftsQuery('العالمين'));
      assert.equal(ayahHits.length, 1);
      assert.equal(ayahHits[0].surah, 1);
      assert.equal(ayahHits[0].number_in_surah, 2);

      const athkarHits = db.prepare(`
        SELECT i.item_id
        FROM fts_athkar f JOIN athkar_items i ON i.rowid = f.rowid
        WHERE fts_athkar MATCH ?
      `).all(ftsQuery('سبحان الله'));
      assert.ok(athkarHits.length >= 1);

      const cityHits = db.prepare(`
        SELECT c.name_en
        FROM fts_cities f JOIN cities c ON c.rowid = f.rowid
        WHERE fts_cities MATCH ?
      `).all(ftsQuery('القاهره'));
      assert.equal(cityHits.length, 1);
      assert.equal(cityHits[0].name_en, 'Cairo');
    } finally {
      db.close();
    }
  } finally {
    rmSync(dir, { recursive: true, force: true });
  }
});

test('classifyAthkarGroup deterministically maps representative chapters to all 7 groups', () => {
  assert.equal(classifyAthkarGroup('أذكار الصباح والمساء'), 'morning_evening');
  assert.equal(classifyAthkarGroup('دعاء الذهاب إلى المسجد'), 'prayer_mosque');
  assert.equal(classifyAthkarGroup('أذكار الاستيقاظ من النوم'), 'sleep_waking');
  assert.equal(classifyAthkarGroup('دعاء دخول المنزل'), 'daily_home');
  assert.equal(classifyAthkarGroup('دعاء الكرب والهم'), 'distress_ruqyah');
  assert.equal(classifyAthkarGroup('دعاء عند نزول المطر'), 'travel_weather');
  assert.equal(classifyAthkarGroup('دعاء المسافر للمقيم'), 'travel_weather');
  assert.equal(classifyAthkarGroup('الاستغفار والتسبيح'), 'praise_istighfar');
});

test('real bundled content.db has full non-stub corpus (604 pages, 6236 ayahs, 7 groups, >=80 athkar, FTS5)', () => {
  const realDbPath = resolve(HERE, '..', '..', '..', 'apps', 'ios-native', 'Resources', 'content.db');
  assert.ok(existsSync(realDbPath), `missing built content.db at ${realDbPath} — run build-content-db.mjs first`);

  const db = new DatabaseSync(realDbPath, { readOnly: true });
  try {
    db.exec('PRAGMA query_only = ON;');
    assert.equal(db.prepare('PRAGMA journal_mode;').get().journal_mode.toLowerCase(), 'delete');

    const count = (sql) => db.prepare(sql).get().n;
    assert.equal(count('SELECT COUNT(*) AS n FROM mushaf_pages'), 604);
    assert.equal(count('SELECT COUNT(*) AS n FROM surahs'), 114);
    assert.equal(count('SELECT COUNT(*) AS n FROM ayahs'), 6236);
    assert.equal(count(`SELECT COUNT(*) AS n FROM tafsirs WHERE book_id = 'muyassar'`), 6236);
    assert.equal(count(`SELECT COUNT(*) AS n FROM translations WHERE book_id = 'en_sahih'`), 6236);
    assert.equal(count('SELECT COUNT(*) AS n FROM athkar_groups'), 7);
    assert.ok(count('SELECT COUNT(*) AS n FROM athkar_items') >= 80, 'expected >=80 real athkar items');

    // Every one of the 7 canonical groups must be populated
    const groupCounts = db.prepare(`
      SELECT g.group_id, COUNT(i.item_id) AS n
      FROM athkar_groups g
      LEFT JOIN athkar_categories c ON c.group_id = g.group_id
      LEFT JOIN athkar_items i ON i.category_id = c.category_id
      GROUP BY g.group_id
    `).all();
    assert.equal(groupCounts.length, 7);
    for (const g of groupCounts) {
      assert.ok(g.n > 0, `athkar group ${g.group_id} must be non-empty`);
    }

    // Distinct real Quran ayahs on page 1 vs page 18
    const p1 = db.prepare('SELECT ayah_number FROM ayahs WHERE page = 1 ORDER BY ayah_number').all().map((r) => r.ayah_number);
    const p18 = db.prepare('SELECT ayah_number FROM ayahs WHERE page = 18 ORDER BY ayah_number').all().map((r) => r.ayah_number);
    assert.ok(p1.length === 7, `page 1 should have 7 ayahs (Al-Fatihah), got ${p1.length}`);
    assert.ok(p18.length > 0, 'page 18 must have real ayahs');
    assert.notDeepEqual(p1, p18);

    // FTS5 search hits across real Quran and Athkar
    const kursiHits = db.prepare('SELECT rowid FROM fts_ayahs WHERE fts_ayahs MATCH ? LIMIT 5').all(ftsQuery('الحي القيوم'));
    assert.ok(kursiHits.length >= 1, 'expected FTS5 hits for Ayat Al-Kursi');
    const athkarHits = db.prepare('SELECT rowid FROM fts_athkar WHERE fts_athkar MATCH ? LIMIT 5').all(ftsQuery('سبحان الله'));
    assert.ok(athkarHits.length >= 1, 'expected FTS5 hits for Athkar');
  } finally {
    db.close();
  }
});
