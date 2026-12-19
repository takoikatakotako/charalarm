use std::{env, fs, time::Instant};

use charalarm_chibi::ChibiEngine;

fn main() -> Result<(), String> {
    let [voice, path, text]: [String; 3] = env::args()
        .skip(1)
        .collect::<Vec<_>>()
        .try_into()
        .map_err(|_| "usage: speak <mio|yamato> <output.wav> <Japanese text>")?;
    let start = Instant::now();
    let engine = ChibiEngine::new()?;
    let loaded = Instant::now();
    let wav = engine.synthesize(&text, &voice)?;
    println!(
        "load={:.1} ms, synthesis={:.1} ms, WAV={:.2} s",
        (loaded - start).as_secs_f64() * 1_000.0,
        loaded.elapsed().as_secs_f64() * 1_000.0,
        (wav.len() - 44) as f64 / 48_000.0
    );
    fs::write(path, wav).map_err(|error| error.to_string())
}
