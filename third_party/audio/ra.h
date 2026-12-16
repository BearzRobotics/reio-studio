/* SPDX-License-Identifier: GPL-2.0-or-later */
/* Small non-blocking interface to the sound devices, for Zig (no C headers translated).
 *
 * Nothing here blocks and nothing calls back into the program: the audio thread only moves
 * samples through a lock-free buffer, and the program polls from its own thread.
 * All samples are signed 16-bit, interleaved. use_null selects miniaudio's null backend
 * (plays nothing, records silence, keeps real time) for tests and machines without sound. */
#ifndef RA_H
#define RA_H
#include <stddef.h>
#include <stdint.h>

typedef struct ra_play ra_play;
/* Open the default playback device for a clip. The samples are copied. NULL on failure
 * (no device, bad arguments, out of memory). The clip starts at once. */
ra_play *ra_play_open(const int16_t *samples, uint64_t frames, uint32_t rate, uint32_t channels, int use_null);
/* Frames played so far (never more than the clip length). */
uint64_t ra_play_position(const ra_play *p);
/* 1 once the whole clip has been played. */
int ra_play_done(const ra_play *p);
/* Stops and frees. Safe to call at any time, once. */
void ra_play_close(ra_play *p);

typedef struct ra_rec ra_rec;
/* Open the default capture device and start recording. NULL on failure (no device,
 * permission refused, bad arguments). Mono or stereo. */
ra_rec *ra_rec_open(uint32_t rate, uint32_t channels, int use_null);
/* Copy up to max_frames captured frames into out; returns the number copied (0 when none are
 * waiting). Call often (every ~50 ms): the buffer holds about 2 seconds. */
size_t ra_rec_read(ra_rec *r, int16_t *out, size_t max_frames);
/* Frames lost because the program did not read in time (should stay 0). */
uint64_t ra_rec_dropped(const ra_rec *r);
/* Highest absolute sample seen since the previous call, 0..32767: for a level meter. */
int ra_rec_peak(ra_rec *r);
void ra_rec_close(ra_rec *r);

/* Human-readable name of the backend in use, for diagnostics ("PulseAudio", "WASAPI", "Null"...). */
const char *ra_play_backend(const ra_play *p);
const char *ra_rec_backend(const ra_rec *r);

#endif
