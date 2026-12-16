# Audio: listening and recording

Purpose: play clips, and record your own voice for later comparison. The program shows what the clips are and where they came from; it never judges what you record. There is no pronunciation scoring, no speech recognition and no upload of any kind.

Open the **Audio** tab. Prerequisite for sound: a working sound system (PulseAudio, PipeWire or ALSA on Linux; the normal Windows audio service). Prerequisite for recording: a microphone this program is allowed to use.

```text
+--------------------------------------------------------------+
| [● Record] [■ Stop and save] [ ] Link the next recording ... |
| Not recording.  /  ● RECORDING 0:07 (stops by itself at 2:00) |
| =====level meter=======                                      |
| message line (what just happened, or why something refused)  |
| +----------------------------------------------------------+ |
| | your recording · rec-20261215-193000-1 · 2026-12-15T... | |  list: newest first,
| | from Example Author · Example tone · CC0-1.0            | |  yours, then clips
| +----------------------------------------------------------+ |  made by others
| [▶ Play] [■ Stop playing] [Delete…]                          |
| details of the selected clip                                 |
| > Add a clip made by someone else (you must have the right…) |
+--------------------------------------------------------------+
```

## Reference clips: none are included

This program ships **no** audio. Free recordings of speech sounds exist (see `docs/data/asset-permissions.md` for what was found and under which licences), but:

- the best-known sets are labelled with IPA names, and linking an IPA-named clip to an RE_iO sound needs a reviewed mapping that does not exist yet (`docs/data/mapping-limitations.md`);
- their licences differ per file (CC BY-SA, CC0, older GFDL-only), so each clip must be checked and credited individually.

So you add clips yourself, and the program refuses any clip that does not state **author**, **source address** and **licence**.

### Add a clip made by someone else

1. Open **Add a clip made by someone else** (the arrow at the bottom of the tab).
2. **Choose WAV file…** and pick a 16-bit PCM WAV file (mono or stereo, 8 to 96 kHz, at most 8 MiB). Other formats are refused, not converted: convert them first with a tool you trust (for example `ffmpeg -i in.ogg -ac 1 out.wav`).
3. Fill **Short id** (lower-case letters, digits, `.`, `_`, `-`), **Author**, **Source address** (`https://…`) and **Licence** (for example `CC0-1.0`). Title, licence address and the source's own label are optional.
4. **Sound it shows** is optional (`U+E000` form). It is your claim and is stored and shown as **not reviewed**; the program does not check it.
5. Press **Add clip**. A message says what happened. If a required field is missing nothing is written.

The file is copied into the clip library folder and its SHA-256 is recorded. Every time you play it the file must still match; if it was altered you see "the file no longer matches the checksum…" and nothing plays.

You are responsible for having the right to use a clip. The program records the licence you state; it cannot verify it.

## Record your own voice

1. Optionally select a sound in the **Explorer** tab, then tick **Link the next recording to the sound selected in the Explorer**. The link is stored as *not reviewed*.
2. Press **● Record**. The microphone opens only now. The tab shows **● RECORDING** with the elapsed time, a level readout in percent and a level meter, and the window title becomes "Recording - RE_iO Studio" so it is visible from other tabs.
3. Press **■ Stop and save**. The recording is written as a WAV file and appears in the list.

Recording also stops and is saved by itself when the length limit is reached (default 2 minutes), and when you close the window while recording. If the microphone cannot be opened you see a message and nothing is recorded.

Recordings are made mono, 16-bit, at 44.1 kHz by default.

### Where recordings are saved, and how to change it

| | Linux | Windows |
|---|---|---|
| Recordings (default) | `~/.local/share/reio-studio/recordings/` | `%LOCALAPPDATA%\reio-studio\recordings\` |
| Clips made by others (default) | `~/.local/share/reio-studio/clips/` | `%LOCALAPPDATA%\reio-studio\clips\` |

Each folder holds the WAV files and a `library.json` manifest (`reio-clips(5)`). To change a folder, set `audio.recordings_dir` or `audio.clips_dir` to an absolute path in the configuration file (`reio-studio-config(5)`), then restart. Also configurable: `audio.sample_rate` (16000, 22050, 44100 or 48000) and `audio.max_recording_seconds` (1 to 600). Existing recordings are not moved when you change the folder: copy the folder's contents yourself.

Back up by copying the folder. Recordings are never deleted except by you.

## Play, delete

- Select a clip in the list and press **▶ Play**. **■ Stop playing** stops it. Starting a recording stops playback.
- **Delete…** asks first, then removes the clip from the library and deletes its file. This cannot be undone.

## What is stored about a clip

Select a clip to see its details: id and file, when it was made (recordings), author, source, licence, the source's own label, and any link to a sound with the words "not reviewed" unless someone marked it reviewed in the manifest.

## Limits and honest caveats

- Voices of other people are personal data in some places. Recordings you make are yours to keep or share; clips of other people stay under their licence.
- Only uncompressed WAV is read. Nothing is decoded by third-party codecs, which keeps files you add from reaching complex parsers.
- Playback and recording use the default devices; there is no device chooser yet.
- Not tested: real microphones and speakers (tests used a silent test device), Wayland, Windows, screen readers.

## For testing without sound hardware

Set the environment variable `REIO_STUDIO_AUDIO=null` before starting: playback plays nothing, recording captures silence, both in real time. Never set it in normal use.

See `troubleshooting.md` if recording or playback fails.
