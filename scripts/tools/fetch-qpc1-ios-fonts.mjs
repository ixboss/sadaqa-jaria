#!/usr/bin/env node
// ============================================================================
// fetch-qpc1-ios-fonts.mjs — Deterministic QPC V1 (1405H) 604-page TTF fetcher
// & strict cmap <-> content.db code_v1 parity verifier for iOS QPC1Fonts/.
//
// Source: quran/quran.com-frontend-next public/fonts/quran/hafs/v1/ttf/p1..p604.ttf
// Target: apps/ios-native/Resources/QPC1Fonts/p1.ttf .. p604.ttf
// Resumable: skips already-present valid TrueType files.
// ============================================================================
import { mkdirSync, writeFileSync, existsSync, statSync, readFileSync } from 'node:fs';
import { join, dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
import { execFileSync } from 'node:child_process';

const ROOT = join(dirname(fileURLToPath(import.meta.url)), '..', '..');
const DEST = join(ROOT, 'apps', 'ios-native', 'Resources', 'QPC1Fonts');
const CONTENT_DB = join(ROOT, 'apps', 'ios-native', 'Resources', 'content.db');
const BASE_URL = 'https://raw.githubusercontent.com/quran/quran.com-frontend-next/master/public/fonts/quran/hafs/v1/ttf/';
const TOTAL_PAGES = 604;
const CONCURRENCY = 16;

function isValidTtfBuffer(buf) {
  if (!buf || buf.length < 1024) return false;
  const sfnt = buf.readUInt32BE(0);
  return sfnt === 0x00010000 || sfnt === 0x74727565;
}

async function fetchWithRetry(url, retries = 3) {
  let lastErr;
  for (let attempt = 1; attempt <= retries; attempt++) {
    try {
      const res = await fetch(url);
      if (!res.ok) throw new Error(`HTTP ${res.status} for ${url}`);
      const buf = Buffer.from(await res.arrayBuffer());
      if (!isValidTtfBuffer(buf)) throw new Error(`Invalid TTF header for ${url}`);
      return buf;
    } catch (err) {
      lastErr = err;
      if (attempt < retries) await new Promise((r) => setTimeout(r, 300 * attempt));
    }
  }
  throw lastErr;
}

async function main() {
  mkdirSync(DEST, { recursive: true });
  const pages = Array.from({ length: TOTAL_PAGES }, (_, i) => i + 1);
  let nextIdx = 0;
  let downloaded = 0;
  let skipped = 0;
  let totalBytes = 0;

  async function worker() {
    while (true) {
      const idx = nextIdx++;
      if (idx >= pages.length) return;
      const p = pages[idx];
      const fileName = `p${p}.ttf`;
      const outPath = join(DEST, fileName);
      if (existsSync(outPath) && statSync(outPath).size > 1024) {
        const existing = readFileSync(outPath);
        if (isValidTtfBuffer(existing)) {
          skipped++;
          totalBytes += existing.length;
          continue;
        }
      }
      const buf = await fetchWithRetry(`${BASE_URL}${fileName}`);
      writeFileSync(outPath, buf);
      downloaded++;
      totalBytes += buf.length;
      if ((downloaded + skipped) % 100 === 0) {
        console.log(`  …${downloaded + skipped}/${TOTAL_PAGES} ready`);
      }
    }
  }

  await Promise.all(Array.from({ length: CONCURRENCY }, () => worker()));
  console.log(`Fetched QPC1 TTFs: ${downloaded} downloaded, ${skipped} cached (${(totalBytes / 1024 / 1024).toFixed(2)} MB)`);

  // Strict V1 font <-> V1 code_v1 cmap parity verification across all 604 pages
  if (existsSync(CONTENT_DB)) {
    const pyCheck = `
import os, sqlite3, struct, sys
dest, db_path = sys.argv[1], sys.argv[2]

def parse_cmap(data):
    sfnt, num_tables = struct.unpack('>IH', data[:6])
    assert sfnt in (0x00010000, 0x74727565)
    cmap_off = None
    for i in range(num_tables):
        tag, _, off, _ = struct.unpack('>4sIII', data[12+i*16:28+i*16])
        if tag == b'cmap':
            cmap_off = off
            break
    assert cmap_off is not None
    _, num_sub = struct.unpack('>HH', data[cmap_off:cmap_off+4])
    cps = set()
    for i in range(num_sub):
        _, _, sub_off = struct.unpack('>HHI', data[cmap_off+4+i*8:cmap_off+12+i*8])
        abs_off = cmap_off + sub_off
        fmt = struct.unpack('>H', data[abs_off:abs_off+2])[0]
        if fmt == 4:
            _, _, seg_x2 = struct.unpack('>HHH', data[abs_off+2:abs_off+8])
            scnt = seg_x2 // 2
            ends = struct.unpack(f'>{scnt}H', data[abs_off+14:abs_off+14+seg_x2])
            s_off = abs_off + 16 + seg_x2
            starts = struct.unpack(f'>{scnt}H', data[s_off:s_off+seg_x2])
            d_off = s_off + seg_x2
            deltas = struct.unpack(f'>{scnt}h', data[d_off:d_off+seg_x2])
            r_off = d_off + seg_x2
            roffs = struct.unpack(f'>{scnt}H', data[r_off:r_off+seg_x2])
            for s in range(scnt):
                sc, ec, delta, ro = starts[s], ends[s], deltas[s], roffs[s]
                if sc == 0xFFFF: continue
                for cp in range(sc, ec + 1):
                    if ro == 0:
                        gid = (cp + delta) & 0xFFFF
                    else:
                        idx_off = r_off + s*2 + ro + (cp - sc)*2
                        gid = struct.unpack('>H', data[idx_off:idx_off+2])[0]
                        if gid != 0: gid = (gid + delta) & 0xFFFF
                    if gid != 0: cps.add(cp)
        elif fmt == 12:
            ng = struct.unpack('>I', data[abs_off+12:abs_off+16])[0]
            for g in range(ng):
                sc, ec, sg = struct.unpack('>III', data[abs_off+16+g*12:abs_off+28+g*12])
                for cp in range(sc, ec + 1):
                    if sg + (cp - sc) != 0: cps.add(cp)
    return cps

conn = sqlite3.connect(db_path)
by_page = {}
for p, g in conn.execute("SELECT page_number, glyphs_qpc FROM mushaf_words"):
    s = by_page.setdefault(p, set())
    for ch in g:
        if not ch.isspace():
            s.add(ord(ch))

assert len(by_page) == 604, f"Expected 604 pages in DB, got {len(by_page)}"
missing_total = 0
checked_cps = 0
for p in range(1, 605):
    fpath = os.path.join(dest, f"p{p}.ttf")
    assert os.path.isfile(fpath) and os.path.getsize(fpath) > 1024, f"Missing/empty {fpath}"
    cmap = parse_cmap(open(fpath, 'rb').read())
    need = by_page[p]
    checked_cps += len(need)
    miss = need - cmap
    if miss:
        missing_total += len(miss)
        print(f"MISMATCH page {p}: {len(miss)} missing codepoints", file=sys.stderr)
assert missing_total == 0, f"Found {missing_total} missing QPC1 glyphs"
print(f"PARITY OK: 604/604 TTFs verified, {checked_cps} unique page-glyph mappings, 0 .notdef")
`;
    const out = execFileSync('python3', ['-c', pyCheck, DEST, CONTENT_DB], { encoding: 'utf8' });
    process.stdout.write(out);
  }
}

main().catch((err) => {
  console.error('QPC1 iOS font fetch failed:', err.message);
  process.exit(1);
});
