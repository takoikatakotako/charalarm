#ifndef CHARALARM_CHIBI_H
#define CHARALARM_CHIBI_H

#include <stddef.h>
#include <stdint.h>

typedef struct ChibiEngine ChibiEngine;
typedef struct ChibiAudio ChibiAudio;

// Returns NULL on failure. The caller owns the engine and serializes calls to it.
ChibiEngine *chibi_engine_create(void);
void chibi_engine_destroy(ChibiEngine *engine);

// Input is a UTF-8, NFKC-normalized Japanese utterance and a voice name.
// Returns an owned mono 16-bit PCM WAV, or NULL on failure.
ChibiAudio *chibi_engine_synthesize(const ChibiEngine *engine, const char *text, const char *voice);
const uint8_t *chibi_audio_bytes(const ChibiAudio *audio);
size_t chibi_audio_size(const ChibiAudio *audio);
void chibi_audio_destroy(ChibiAudio *audio);

#endif
