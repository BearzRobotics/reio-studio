// SPDX-License-Identifier: GPL-2.0-or-later
#include "miniaudio.h"
#include "ra.h"
#include <stdlib.h>
#include <string.h>

/* ---- playback ---- */

struct ra_play {
    ma_context ctx;
    int have_ctx;
    ma_device dev;
    int have_dev;
    int16_t *samples;
    uint64_t frames;
    uint32_t channels;
    volatile uint64_t pos; /* written by the audio thread only */
};

static void play_cb(ma_device *dev, void *output, const void *input, ma_uint32 count) {
    ra_play *p = (ra_play *)dev->pUserData;
    (void)input;
    uint64_t left = p->frames - p->pos;
    ma_uint32 n = left < count ? (ma_uint32)left : count;
    if (n) memcpy(output, p->samples + p->pos * p->channels, (size_t)n * p->channels * 2);
    if (n < count) memset((char *)output + (size_t)n * p->channels * 2, 0, (size_t)(count - n) * p->channels * 2);
    p->pos += n;
}

static int init_ctx(ma_context *ctx, int *have, int use_null) {
    ma_backend nb[] = { ma_backend_null };
    ma_context_config cc = ma_context_config_init();
    if (ma_context_init(use_null ? nb : NULL, use_null ? 1 : 0, &cc, ctx) != MA_SUCCESS) return 0;
    *have = 1;
    return 1;
}

ra_play *ra_play_open(const int16_t *samples, uint64_t frames, uint32_t rate, uint32_t channels, int use_null) {
    if (!samples || frames == 0 || channels < 1 || channels > 2 || rate < 8000 || rate > 96000) return NULL;
    if (frames > (uint64_t)1 << 31) return NULL;
    ra_play *p = calloc(1, sizeof *p);
    if (!p) return NULL;
    size_t bytes = (size_t)frames * channels * 2;
    p->samples = malloc(bytes);
    if (!p->samples) { free(p); return NULL; }
    memcpy(p->samples, samples, bytes);
    p->frames = frames;
    p->channels = channels;
    if (!init_ctx(&p->ctx, &p->have_ctx, use_null)) goto fail;
    ma_device_config cfg = ma_device_config_init(ma_device_type_playback);
    cfg.playback.format = ma_format_s16;
    cfg.playback.channels = channels;
    cfg.sampleRate = rate;
    cfg.dataCallback = play_cb;
    cfg.pUserData = p;
    if (ma_device_init(&p->ctx, &cfg, &p->dev) != MA_SUCCESS) goto fail;
    p->have_dev = 1;
    if (ma_device_start(&p->dev) != MA_SUCCESS) goto fail;
    return p;
fail:
    ra_play_close(p);
    return NULL;
}

uint64_t ra_play_position(const ra_play *p) { return p->pos; }
int ra_play_done(const ra_play *p) { return p->pos >= p->frames; }
const char *ra_play_backend(const ra_play *p) { return ma_get_backend_name(p->ctx.backend); }

void ra_play_close(ra_play *p) {
    if (!p) return;
    if (p->have_dev) ma_device_uninit(&p->dev); /* stops the audio thread before the buffer goes */
    if (p->have_ctx) ma_context_uninit(&p->ctx);
    free(p->samples);
    free(p);
}

/* ---- capture ---- */

struct ra_rec {
    ma_context ctx;
    int have_ctx;
    ma_device dev;
    int have_dev;
    ma_pcm_rb rb;
    int have_rb;
    uint32_t channels;
    volatile uint64_t dropped;
    volatile int peak;
};

static void rec_cb(ma_device *dev, void *output, const void *input, ma_uint32 count) {
    ra_rec *r = (ra_rec *)dev->pUserData;
    const int16_t *in = (const int16_t *)input;
    (void)output;
    int pk = r->peak;
    for (size_t i = 0; i < (size_t)count * r->channels; i++) {
        int v = in[i] < 0 ? -(int)in[i] : in[i];
        if (v > pk) pk = v;
    }
    r->peak = pk > 32767 ? 32767 : pk;
    ma_uint32 done = 0;
    while (done < count) {
        ma_uint32 want = count - done;
        void *dst;
        if (ma_pcm_rb_acquire_write(&r->rb, &want, &dst) != MA_SUCCESS || want == 0) break;
        memcpy(dst, in + (size_t)done * r->channels, (size_t)want * r->channels * 2);
        ma_pcm_rb_commit_write(&r->rb, want);
        done += want;
    }
    if (done < count) r->dropped += count - done;
}

ra_rec *ra_rec_open(uint32_t rate, uint32_t channels, int use_null) {
    if (channels < 1 || channels > 2 || rate < 8000 || rate > 96000) return NULL;
    ra_rec *r = calloc(1, sizeof *r);
    if (!r) return NULL;
    r->channels = channels;
    if (ma_pcm_rb_init(ma_format_s16, channels, rate * 2, NULL, NULL, &r->rb) != MA_SUCCESS) { free(r); return NULL; }
    r->have_rb = 1;
    if (!init_ctx(&r->ctx, &r->have_ctx, use_null)) goto fail;
    ma_device_config cfg = ma_device_config_init(ma_device_type_capture);
    cfg.capture.format = ma_format_s16;
    cfg.capture.channels = channels;
    cfg.sampleRate = rate;
    cfg.dataCallback = rec_cb;
    cfg.pUserData = r;
    if (ma_device_init(&r->ctx, &cfg, &r->dev) != MA_SUCCESS) goto fail;
    r->have_dev = 1;
    if (ma_device_start(&r->dev) != MA_SUCCESS) goto fail;
    return r;
fail:
    ra_rec_close(r);
    return NULL;
}

size_t ra_rec_read(ra_rec *r, int16_t *out, size_t max_frames) {
    size_t done = 0;
    while (done < max_frames) {
        ma_uint32 want = (ma_uint32)(max_frames - done > 4096 ? 4096 : max_frames - done);
        void *src;
        if (ma_pcm_rb_acquire_read(&r->rb, &want, &src) != MA_SUCCESS || want == 0) break;
        memcpy(out + done * r->channels, src, (size_t)want * r->channels * 2);
        ma_pcm_rb_commit_read(&r->rb, want);
        done += want;
    }
    return done;
}

uint64_t ra_rec_dropped(const ra_rec *r) { return r->dropped; }
int ra_rec_peak(ra_rec *r) { int p = r->peak; r->peak = 0; return p; }
const char *ra_rec_backend(const ra_rec *r) { return ma_get_backend_name(r->ctx.backend); }

void ra_rec_close(ra_rec *r) {
    if (!r) return;
    if (r->have_dev) ma_device_uninit(&r->dev);
    if (r->have_ctx) ma_context_uninit(&r->ctx);
    if (r->have_rb) ma_pcm_rb_uninit(&r->rb);
    free(r);
}
