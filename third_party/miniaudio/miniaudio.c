// SPDX-License-Identifier: GPL-2.0-or-later
// Compiles the single-header miniaudio library (public domain / MIT-0) into one object.
// Only device I/O is wanted: no decoders, encoders, resource manager, engine, node graph or
// generators. WAV files are read and written by src/core/wav.zig, never by miniaudio.
#define MA_NO_DECODING
#define MA_NO_ENCODING
#define MA_NO_RESOURCE_MANAGER
#define MA_NO_NODE_GRAPH
#define MA_NO_ENGINE
#define MA_NO_GENERATION
#define MINIAUDIO_IMPLEMENTATION
#include "miniaudio.h"
