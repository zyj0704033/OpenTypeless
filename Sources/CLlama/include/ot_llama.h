// A small C interface to llama.cpp for speech models (audio in, text out).
#ifndef OT_LLAMA_H
#define OT_LLAMA_H
#include <stddef.h>
#include <stdint.h>

typedef struct ot_llama ot_llama;

// backend_dir: folder with loadable ggml backends, or NULL when they are linked in (macOS).
// Returns NULL on failure.
ot_llama * ot_llama_load(const char * model, const char * mmproj, const char * backend_dir, int32_t threads);
void ot_llama_free(ot_llama * s);

// The marker to put in the prompt where the audio goes.
const char * ot_llama_audio_marker(void);

// Greedy decoding. Writes NUL-terminated UTF-8 to out and returns its length, or a negative error.
int32_t ot_llama_run(ot_llama * s, const char * prompt, const float * samples, size_t n_samples,
                     int32_t max_tokens, char * out, size_t out_size);
#endif
