// Copyright 2026 Sakasegawa
// SPDX-License-Identifier: Apache-2.0
// Adapted from chibi-runtime/js/frontend.js (6cbf2d30): ported the Japanese
// sentence splitting and layer 1 input conversion to Rust for the native bridge.

use chibi_tts::config::Config;
use chibi_yomi::layer1::Layer1;

const ENDS: &str = "。．！？!?…";
const OPENING: &str = "「『（(【〈《“‘";
const CLOSING: &str = "」』）)】〉》\"'”’";

pub fn finished(text: &str) -> String {
    match text
        .trim_end_matches(|c| CLOSING.contains(c))
        .chars()
        .next_back()
    {
        Some(c) if ENDS.contains(c) || "、，,".contains(c) => text.into(),
        _ => format!("{text}。"),
    }
}

pub fn sentences(text: &str) -> Vec<&str> {
    let mut sentences = Vec::new();
    for line in text.lines() {
        let mut start = 0;
        let mut depth = 0usize;
        let mut ended = false;
        let mut chars = line.char_indices().peekable();
        let mut previous = None;
        while let Some((index, c)) = chars.next() {
            if ended && !CLOSING.contains(c) && !ENDS.contains(c) {
                sentences.push(&line[start..index]);
                start = index;
                ended = false;
            }
            if OPENING.contains(c) {
                depth += 1;
            } else if CLOSING.contains(c) {
                depth = depth.saturating_sub(1);
            } else if ENDS.contains(c) && depth == 0 {
                let decimal = c == '．'
                    && previous.is_some_and(char::is_numeric)
                    && chars.peek().is_some_and(|&(_, next)| next.is_numeric());
                ended |= !decimal;
            }
            previous = Some(c);
        }
        if start < line.len() {
            sentences.push(&line[start..]);
        }
    }
    sentences
}

pub fn split_long(text: &str) -> Option<(&str, &str)> {
    let middle = text.char_indices().nth(text.chars().count() / 2)?.0;
    let split = text
        .char_indices()
        .filter_map(|(i, c)| "、，,；;：:".contains(c).then_some(i + c.len_utf8()))
        .filter(|&i| i < text.len() && !text[i..].trim().is_empty())
        .min_by_key(|i| i.abs_diff(middle))
        .unwrap_or(middle);
    (split > 0).then(|| text.split_at(split))
}

struct Mora<'a> {
    onsets: Vec<&'a str>,
    end: usize,
    after: &'a str,
}

const MORA_ENDS: &[&str] = &["a", "i", "u", "e", "o", "A", "I", "U", "E", "O", "N", "cl"];
const VOICELESS: &[&str] = &[
    "k", "s", "t", "h", "p", "f", "sh", "ch", "ts", "ky", "hy", "py", "fy", "ty", "kw",
];
const FRICATIVES: &[&str] = &["s", "sh", "h", "f", "hy", "fy"];
const FINALS: &[&str] = &["_", "?", "!", "<eos>"];
const BOUNDARIES: &[&str] = &["<sp>", "_", "?", "!", "<eos>"];
const FALL: u8 = 3;

pub fn model_input(layer: Layer1, config: &Config) -> Result<(Vec<usize>, Vec<usize>), String> {
    let mut symbols: Vec<&str> = layer.symbols.iter().map(String::as_str).collect();
    if !symbols.iter().any(|symbol| MORA_ENDS.contains(symbol)) {
        return Err("nothing to pronounce".into());
    }
    devoice(&mut symbols, &layer.pitch);
    let unknown = config
        .symbols
        .iter()
        .position(|s| s == "<unk>")
        .ok_or("missing <unk>")?;
    let ids = symbols
        .iter()
        .map(|symbol| {
            config
                .symbols
                .iter()
                .position(|s| s == symbol)
                .unwrap_or(unknown)
        })
        .collect();
    let stress = layer
        .pitch
        .iter()
        .map(|&pitch| {
            if pitch == FALL && config.pitch_values < 4 {
                2
            } else {
                pitch as usize
            }
        })
        .collect();
    Ok((ids, stress))
}

// Rule devoice-v2 from the upstream frontend.
fn devoice(symbols: &mut [&str], pitch: &[u8]) {
    let mut moras: Vec<Mora> = Vec::new();
    let mut onsets = Vec::new();
    for (i, &symbol) in symbols.iter().enumerate() {
        if BOUNDARIES.contains(&symbol) {
            if let Some(last) = moras.last_mut() {
                if last.after.is_empty() || last.after == "<sp>" {
                    last.after = symbol;
                }
            }
        } else if MORA_ENDS.contains(&symbol) {
            moras.push(Mora {
                onsets: std::mem::take(&mut onsets),
                end: i,
                after: "",
            });
        } else if symbol != "<bos>" {
            onsets.push(symbol);
        }
    }
    let candidate = |m: &Mora| {
        matches!(symbols[m.end], "i" | "u")
            && m.onsets.last().is_some_and(|s| VOICELESS.contains(s))
    };
    let can_devoice = |i: usize| {
        let m = &moras[i];
        if FINALS.contains(&m.after) || i + 1 == moras.len() {
            return m.onsets.last() == Some(&"s") && symbols[m.end] == "u";
        }
        let next = &moras[i + 1];
        pitch[m.end] != FALL
            && symbols[next.end] != "cl"
            && next.onsets.first().is_some_and(|s| VOICELESS.contains(s))
    };
    let mut done = vec![false; moras.len()];
    let mut i = 0;
    while i < moras.len() {
        let m = &moras[i];
        if !candidate(m) || (i > 0 && done[i - 1]) || !can_devoice(i) {
            i += 1;
            continue;
        }
        if let Some(next) = moras.get(i + 1) {
            if !FINALS.contains(&m.after)
                && next.onsets.first().is_some_and(|s| FRICATIVES.contains(s))
                && candidate(next)
                && can_devoice(i + 1)
            {
                done[i + 1] = true;
                i += 2;
                continue;
            }
        }
        done[i] = true;
        i += 1;
    }
    for (m, done) in moras.iter().zip(done) {
        if done {
            symbols[m.end] = if symbols[m.end] == "i" { "I" } else { "U" };
        }
    }
}
