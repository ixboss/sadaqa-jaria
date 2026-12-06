//! Exact 5-step Arabic diacritic-insensitive normalizer & FTS5 query builder.
//!
//! Mirrors `packages/core-data/engines/search.js` (REA_SPEC §4.4) verbatim so
//! ingestion-time FTS5 columns and runtime user queries share one pipeline.

use unicode_normalization::UnicodeNormalization;

#[inline]
fn is_tashkeel_or_tatweel(ch: char) -> bool {
    matches!(
        ch,
        '\u{0610}'..='\u{061A}'
            | '\u{0640}'
            | '\u{064B}'..='\u{065F}'
            | '\u{0670}'
            | '\u{06D6}'..='\u{06ED}'
    )
}

#[inline]
fn is_punct(ch: char) -> bool {
    matches!(
        ch,
        '.' | ','
            | ';'
            | ':'
            | '!'
            | '?'
            | '«'
            | '»'
            | '"'
            | '\''
            | '('
            | ')'
            | '-'
            | '—'
            | '–'
            | '['
            | ']'
            | '{'
            | '}'
            | '…'
            | '•'
            | '*'
            | '/'
            | '\\'
            | '|'
            | '+'
            | '_'
            | '='
            | '~'
            | '<'
            | '>'
            | '\u{060C}'
            | '\u{061B}'
            | '\u{06D4}'
            | '\u{FD3E}'
            | '\u{FD3F}'
            | '\u{061F}'
    )
}

/// Canonical 5-step Arabic normalizer (alias of [`normalize_arabic_strict`]).
pub fn normalize_arabic(input: &str) -> String {
    normalize_arabic_strict(input)
}

/// Canonical 5-step Arabic normalization pipeline:
/// 1. Unicode NFC normalization
/// 2. Strip tashkeel, Quranic annotation marks, and tatweel (`U+0640`)
/// 3. Fold Alef variants (`أإآٱ` -> `ا`), `ؤ` -> `و`, `ئ` -> `ي`, and keep
///    standalone hamza (`ء`) only at token start
/// 4. Fold Teh Marbuta (`ة` -> `ه`) and Alef Maksura (`ى` -> `ي`)
/// 5. Replace punctuation with spaces, lowercase, collapse whitespace, trim
pub fn normalize_arabic_strict(input: &str) -> String {
    // Steps 1-3a: NFC, strip tashkeel/tatweel, fold alef/waw/yeh hamza forms.
    let mut stage = String::with_capacity(input.len());
    for ch in input.nfc() {
        if is_tashkeel_or_tatweel(ch) {
            continue;
        }
        let mapped = match ch {
            '\u{0623}' | '\u{0625}' | '\u{0622}' | '\u{0671}' => '\u{0627}',
            '\u{0624}' => '\u{0648}',
            '\u{0626}' => '\u{064A}',
            other => other,
        };
        stage.push(mapped);
    }

    // Steps 3b-5a: Keep standalone hamza (U+0621) only at start or after
    // whitespace, fold teh marbuta / alef maksura, replace punctuation with space.
    let mut folded = String::with_capacity(stage.len());
    let mut prev_is_ws_or_start = true;
    for ch in stage.chars() {
        if ch == '\u{0621}' {
            if prev_is_ws_or_start {
                folded.push(ch);
            }
            prev_is_ws_or_start = false;
            continue;
        }

        let next_ch = match ch {
            '\u{0629}' => '\u{0647}',
            '\u{0649}' => '\u{064A}',
            c if is_punct(c) => ' ',
            other => other,
        };
        prev_is_ws_or_start = ch.is_whitespace();
        folded.push(next_ch);
    }

    // Step 5b: lowercase, collapse whitespace runs to single ASCII space, trim.
    let lowered = folded.to_lowercase();
    let mut out = String::with_capacity(lowered.len());
    let mut first = true;
    for token in lowered.split_whitespace() {
        if !first {
            out.push(' ');
        }
        first = false;
        out.push_str(token);
    }
    out
}

/// Build an FTS5 `MATCH` expression from raw user input.
///
/// Quotes every normalized token and appends a prefix wildcard (`*`) to the
/// final token for type-as-you-search behavior. Returns `None` when the
/// normalized query is empty.
pub fn fts_query(user_input: &str) -> Option<String> {
    let norm = normalize_arabic_strict(user_input);
    if norm.is_empty() {
        return None;
    }
    let terms: Vec<&str> = norm.split(' ').filter(|t| !t.is_empty()).collect();
    if terms.is_empty() {
        return None;
    }
    let last_idx = terms.len() - 1;
    let mut parts = Vec::with_capacity(terms.len());
    for (idx, term) in terms.into_iter().enumerate() {
        let escaped = term.replace('"', "\"\"");
        if idx == last_idx {
            parts.push(format!("\"{escaped}\"*"));
        } else {
            parts.push(format!("\"{escaped}\""));
        }
    }
    Some(parts.join(" "))
}
