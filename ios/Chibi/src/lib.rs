mod frontend;

use std::ffi::{CStr, c_char};
use std::panic::catch_unwind;
use std::ptr;

use chibi_core::gguf;
use chibi_tts::model::{Model as VoiceModel, Options};
use chibi_yomi::{layer1, model::Model as ReadingModel, words::Words};

const VOICE_FILE: &[u8; 3_100_096] =
    include_bytes!(concat!(env!("CHIBI_MODEL_DIR"), "/chibi-tts-int4.gguf"));
const READING_FILE: &[u8; 6_764_960] =
    include_bytes!(concat!(env!("CHIBI_MODEL_DIR"), "/chibi-yomi-int4.gguf"));
const DICTIONARY: &str = include_str!(concat!(env!("CHIBI_MODEL_DIR"), "/words.tsv"));

// GGUF tensor offsets are aligned relative to the file start. include_bytes!
// alone only guarantees byte alignment, which depends on the final linker layout.
#[repr(C, align(32))]
struct AlignedWeights<const N: usize>([u8; N]);

static VOICE_WEIGHTS: AlignedWeights<{ VOICE_FILE.len() }> = AlignedWeights(*VOICE_FILE);
static READING_WEIGHTS: AlignedWeights<{ READING_FILE.len() }> = AlignedWeights(*READING_FILE);

pub struct ChibiEngine {
    voice: VoiceModel<'static>,
    reader: ReadingModel<'static>,
    words: Words,
}

pub struct ChibiAudio(Vec<u8>);

impl ChibiEngine {
    pub fn new() -> Result<Self, String> {
        let voice = VoiceModel::new(&gguf::read(&VOICE_WEIGHTS.0)?)?;
        let reader = ReadingModel::new(&gguf::read(&READING_WEIGHTS.0)?)?;
        let mut words = Words::default();
        words.load(DICTIONARY)?;
        Ok(Self {
            voice,
            reader,
            words,
        })
    }

    pub fn synthesize(&self, text: &str, voice: &str) -> Result<Vec<u8>, String> {
        self.synthesize_cancellable(text, voice, &|| false)
    }

    fn synthesize_cancellable(
        &self,
        text: &str,
        voice: &str,
        should_cancel: &impl Fn() -> bool,
    ) -> Result<Vec<u8>, String> {
        let voice = self
            .voice
            .config
            .voices
            .iter()
            .position(|name| name == voice)
            .ok_or("unknown chibi voice")?;
        let options = Options {
            voice,
            speed: 1.0,
            pitch_shift: 0.0,
            pitch_range: 1.0,
            seed: 0,
        };
        let mut samples = Vec::new();
        // The app submits individual conversation chunks. Bound the work for direct C callers too.
        if text.chars().count() > 512 {
            return Err("utterance is too long".into());
        }
        for sentence in frontend::sentences(text) {
            self.synthesize_sentence(sentence.trim(), &options, &mut samples, should_cancel)?;
        }
        check_cancellation(should_cancel)?;
        wav(&samples, self.voice.config.sample_rate as u32)
    }

    fn synthesize_sentence(
        &self,
        text: &str,
        options: &Options,
        samples: &mut Vec<f32>,
        should_cancel: &impl Fn() -> bool,
    ) -> Result<(), String> {
        check_cancellation(should_cancel)?;
        if !text.chars().any(char::is_alphanumeric) {
            return Ok(());
        }
        let text_with_mark = frontend::finished(text);
        let substituted = self.words.substitute(&text_with_mark);
        let input = self
            .reader
            .read(&substituted)
            .and_then(|reading| layer1::layer1(&substituted, &reading.tokens, &reading.long));

        let split_reason = match input {
            Ok(layer) if layer.symbols.len() <= self.voice.config.max_tokens - 12 => {
                let (ids, stress) = frontend::model_input(layer, &self.voice.config)?;
                check_cancellation(should_cancel)?;
                match self.voice.synthesize(&ids, &stress, options, None, None) {
                    Ok(clip) => {
                        check_cancellation(should_cancel)?;
                        samples.extend(clip.audio);
                        return Ok(());
                    }
                    // The decoder can fill its frame budget before reaching the phoneme limit.
                    Err(error) if error.contains("max_frames: split the text") => error,
                    Err(error) => return Err(error),
                }
            }
            Ok(_) => "too many phonemes".into(),
            Err(error) => error,
        };
        let (first, rest) = frontend::split_long(text).ok_or(split_reason)?;
        self.synthesize_sentence(first, options, samples, should_cancel)?;
        self.synthesize_sentence(rest, options, samples, should_cancel)
    }
}

fn check_cancellation(should_cancel: &impl Fn() -> bool) -> Result<(), String> {
    if should_cancel() {
        return Err("speech synthesis cancelled".into());
    }
    Ok(())
}

fn wav(samples: &[f32], sample_rate: u32) -> Result<Vec<u8>, String> {
    let peak = samples.iter().map(|s| s.abs()).fold(0.0f32, f32::max);
    if peak == 0.0 || samples.iter().any(|s| !s.is_finite()) {
        return Err("no audible PCM".into());
    }
    let scale = (0.99 / peak).min(1.0) * f32::from(i16::MAX);
    let data_size = (samples.len() * 2) as u32;
    let mut wav = Vec::with_capacity(44 + data_size as usize);
    wav.extend_from_slice(b"RIFF");
    wav.extend_from_slice(&(36 + data_size).to_le_bytes());
    wav.extend_from_slice(b"WAVEfmt ");
    wav.extend_from_slice(&16u32.to_le_bytes());
    wav.extend_from_slice(&[1, 0, 1, 0]); // Linear PCM, mono.
    wav.extend_from_slice(&sample_rate.to_le_bytes());
    wav.extend_from_slice(&(sample_rate * 2).to_le_bytes());
    wav.extend_from_slice(&[2, 0, 16, 0]); // Bytes per frame, bits per sample.
    wav.extend_from_slice(b"data");
    wav.extend_from_slice(&data_size.to_le_bytes());
    for sample in samples {
        wav.extend_from_slice(&((sample * scale).round() as i16).to_le_bytes());
    }
    Ok(wav)
}

#[unsafe(no_mangle)]
pub extern "C" fn chibi_engine_create() -> *mut ChibiEngine {
    catch_unwind(|| ChibiEngine::new().ok().map(Box::new).map(Box::into_raw))
        .ok()
        .flatten()
        .unwrap_or(ptr::null_mut())
}

/// # Safety
/// The pointer must be NULL or an engine returned by chibi_engine_create, still owned by the caller.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn chibi_engine_destroy(engine: *mut ChibiEngine) {
    if !engine.is_null() {
        drop(unsafe { Box::from_raw(engine) });
    }
}

/// # Safety
/// The engine must stay alive, and both strings must be valid NUL-terminated UTF-8 for this call.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn chibi_engine_synthesize(
    engine: *const ChibiEngine,
    text: *const c_char,
    voice: *const c_char,
    should_cancel: Option<extern "C" fn() -> bool>,
) -> *mut ChibiAudio {
    if engine.is_null() || text.is_null() || voice.is_null() {
        return ptr::null_mut();
    }
    catch_unwind(|| {
        let engine = unsafe { &*engine };
        let text = unsafe { CStr::from_ptr(text) }.to_str().ok()?;
        let voice = unsafe { CStr::from_ptr(voice) }.to_str().ok()?;
        let wav = engine
            .synthesize_cancellable(text, voice, &|| should_cancel.is_some_and(|check| check()))
            .ok()?;
        Some(Box::into_raw(Box::new(ChibiAudio(wav))))
    })
    .ok()
    .flatten()
    .unwrap_or(ptr::null_mut())
}

/// # Safety
/// The pointer and returned bytes are borrowed from a live ChibiAudio.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn chibi_audio_bytes(audio: *const ChibiAudio) -> *const u8 {
    unsafe { audio.as_ref() }.map_or(ptr::null(), |audio| audio.0.as_ptr())
}

/// # Safety
/// The pointer must be NULL or a live ChibiAudio.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn chibi_audio_size(audio: *const ChibiAudio) -> usize {
    unsafe { audio.as_ref() }.map_or(0, |audio| audio.0.len())
}

/// # Safety
/// The pointer must be NULL or an audio result returned by chibi_engine_synthesize, still owned by the caller.
#[unsafe(no_mangle)]
pub unsafe extern "C" fn chibi_audio_destroy(audio: *mut ChibiAudio) {
    if !audio.is_null() {
        drop(unsafe { Box::from_raw(audio) });
    }
}

#[cfg(test)]
mod tests {
    use std::cell::Cell;

    use super::*;

    #[test]
    fn splits_utterance_that_exceeds_the_frame_budget() {
        let engine = ChibiEngine::new().unwrap();
        let text = "朝の日差しを浴びながら散歩に出かけます、".repeat(9);
        let audio = engine.synthesize(&text, "mio").unwrap();
        assert_eq!(&audio[..4], b"RIFF");
        assert!(audio.len() > 48_000 * 20);
    }

    #[test]
    fn discards_partial_audio_on_cancellation() {
        let engine = ChibiEngine::new().unwrap();
        let checks = Cell::new(0);
        let result = engine.synthesize_cancellable(
            "おはよう！今日は晴れです。",
            "mio",
            &|| {
                checks.set(checks.get() + 1);
                checks.get() == 4
            },
        );
        assert_eq!(result.unwrap_err(), "speech synthesis cancelled");
    }
}
