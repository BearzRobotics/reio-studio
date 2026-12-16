# Provenance: miniaudio

`miniaudio.h` is miniaudio v0.11.26 (2026-10-31) by David Reid, upstream https://github.com/mackron/miniaudio.
It is **unmodified**; sha256 `6b376c7fbb1352ba1e0e432ab66069b335ea9405e45cb6c30b97ef0f3c9c3e0e`.

How it got here: copied on 2026-12-15 from the owner's own repository `BearzRobotics/util-terminal`
(`third_party/miniaudio/`), which records the same version and checksum and a download from upstream on
2026-12-05. This project did not download it from upstream itself, so the upstream match is taken from that record.

Licence: public domain (Unlicense) or MIT No Attribution, your choice. The text is in `LICENSE`.

`miniaudio.c` is ours (GPL-2.0-or-later like the rest of the program): it compiles the header with decoding,
encoding, the resource manager, the engine, the node graph and generators switched off. `../audio/ra.c` is ours
too: a small non-blocking playback and capture wrapper.

Risk: miniaudio is C code running in the program's process. It is given only PCM samples the program produced and
returns only PCM samples; it opens no audio file and parses no untrusted input. Device access loads the system's
sound libraries (PulseAudio, ALSA, JACK on Linux; WASAPI on Windows) at run time.
