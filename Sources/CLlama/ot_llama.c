#include "ot_llama.h"
#include "llama/mtmd-helper.h"
#include "llama/mtmd.h"
#include <stdlib.h>
#include <string.h>

struct ot_llama {
    struct llama_model * model;
    struct llama_context * ctx;
    struct llama_sampler * sampler;
    struct llama_batch_ext * batch;
    mtmd_context * audio;
};

static void quiet(enum ggml_log_level level, const char * text, void * data) {
    (void) data;
    if (level == GGML_LOG_LEVEL_ERROR) fputs(text, stderr);
}

const char * ot_llama_audio_marker(void) { return mtmd_default_marker(); }

ot_llama * ot_llama_load(const char * model, const char * mmproj, const char * backend_dir, int32_t threads) {
    llama_log_set(quiet, NULL);
    mtmd_helper_log_set(quiet, NULL);
    if (backend_dir) ggml_backend_load_all_from_path(backend_dir);
    llama_backend_init();

    ot_llama * s = calloc(1, sizeof(*s));
    if (!s) return NULL;
    struct llama_model_params mp = llama_model_default_params();
    mp.n_gpu_layers = -1;
    s->model = llama_model_load_from_file(model, mp);
    if (!s->model) goto fail;

    struct llama_context_params cp = llama_context_default_params();
    cp.n_ctx = 2048;
    cp.n_batch = 2048;
    cp.n_threads = threads;
    cp.n_threads_batch = threads;
    s->ctx = llama_init_from_model(s->model, cp);
    if (!s->ctx) goto fail;

    struct mtmd_context_params ap = mtmd_context_params_default();
    ap.use_gpu = true;
    ap.print_timings = false;
    ap.n_threads = threads;
    s->audio = mtmd_init_from_file(mmproj, s->model, ap);
    if (!s->audio || !mtmd_support_audio(s->audio)) goto fail;

    s->sampler = llama_sampler_init_greedy();
    s->batch = llama_batch_ext_init(s->ctx);
    if (!s->sampler || !s->batch) goto fail;
    return s;
fail:
    ot_llama_free(s);
    return NULL;
}

void ot_llama_free(ot_llama * s) {
    if (!s) return;
    if (s->batch) llama_batch_ext_free(s->batch);
    if (s->sampler) llama_sampler_free(s->sampler);
    if (s->audio) mtmd_free(s->audio);
    if (s->ctx) llama_free(s->ctx);
    if (s->model) llama_model_free(s->model);
    free(s);
}

int32_t ot_llama_run(ot_llama * s, const char * prompt, const float * samples, size_t n_samples,
                     int32_t max_tokens, char * out, size_t out_size) {
    int32_t result = -1;
    size_t used = 0;
    llama_pos pos = 0;
    if (out_size == 0) return -1;
    out[0] = 0;
    llama_memory_clear(llama_get_memory(s->ctx), true);

    mtmd_bitmap * audio = mtmd_bitmap_init_from_audio(n_samples, samples);
    mtmd_input_chunks * chunks = mtmd_input_chunks_init();
    if (!audio || !chunks) goto done;
    struct mtmd_input_text text = {
        .text = prompt, .text_len = strlen(prompt), .add_special = false, .parse_special = true };
    const mtmd_bitmap * bitmaps[1] = { audio };
    if (mtmd_tokenize(s->audio, chunks, &text, bitmaps, 1) != 0) { result = -2; goto done; }
    if (mtmd_helper_get_n_pos(chunks) + max_tokens > (llama_pos) llama_n_ctx(s->ctx)) { result = -3; goto done; }
    if (mtmd_helper_eval_chunks(s->audio, s->ctx, chunks, 0, 0, (int32_t) llama_n_batch(s->ctx), true, &pos) != 0) {
        result = -4;
        goto done;
    }

    const struct llama_vocab * vocab = llama_model_get_vocab(s->model);
    for (int32_t i = 0; i < max_tokens; i++) {
        llama_token token = llama_sampler_sample(s->sampler, s->ctx, -1);
        if (llama_vocab_is_eog(vocab, token)) break;
        int32_t n = llama_token_to_piece(vocab, token, out + used, (int32_t) (out_size - used - 1), 0, true);
        if (n < 0) break;
        used += (size_t) n;
        out[used] = 0;

        llama_batch_ext_clear(s->batch);
        int32_t k = llama_batch_ext_add_token(s->batch, 0, token);
        if (k < 0) { result = -5; goto done; }
        llama_batch_ext_set_pos(s->batch, k, &pos);
        llama_batch_ext_set_output_logits(s->batch, k, true);
        if (llama_process(s->ctx, LLAMA_PROCESS_TYPE_DECODE, s->batch) != 0) { result = -5; goto done; }
        pos++;
    }
    result = (int32_t) used;
done:
    if (chunks) mtmd_input_chunks_free(chunks);
    if (audio) mtmd_bitmap_free(audio);
    return result;
}
