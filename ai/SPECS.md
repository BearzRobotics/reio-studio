# RE_iO Studio — Project specification

Status: proposed baseline; not a description of implemented features.
MUST indicates a requirement, SHOULD a preferred approach, MAY an option.

## 1. Purpose

Make the systematic representation of human speech in RE_iO accessible to beginners, language learners and researchers. Demonstrate how changing articulatory properties changes a glyph and its meaning. The application is an independent desktop program, not a DKDE shell component. It must work offline and without a DKDE session.

## 2. Platform and design constraints

Use Zig and GTK4 without libadwaita. Linux (Wayland and X11) is the initial target; Windows and macOS are future portability targets, not promised support. Confirm the exact Zig/GTK versions and bindings against DKDE and the developer's toolchain before implementation. Keep the core free of GTK and OS-specific UI dependencies. Prefer system libraries and small justified dependencies; pin versions and document offline build prerequisites. No embedded browser, mandatory account, telemetry, cloud service or AI dependency.

## 3. Source data and authority

Upstream: https://github.com/BearzRobotics/reio-script . Its README describes v0.0.3 as unreviewed and all rights reserved. Obtain explicit permission before bundling or redistributing fonts, charts, CSV, audio or derivative data. Until then support locally supplied assets and synthetic test fixtures. Do not infer permission from public availability or select a license for the designer. Application code licensing is a separate owner decision.

The upstream CSV (`data/REiO-Script-glyphs.csv`) and fonts (`font/REiO-Script.ttf`, `font/REiO-Script-Attested.ttf`) are starting inputs, not final linguistic authority. The reported 2,268 cells, 566 marked attested and PUA range U+E000–U+E8DB are version-specific observations, not permanent constants. Inspect actual headers, chart axes and font cmap before implementing. Never infer voicing order, IPA equivalence or vowel coverage from grid position alone. Preserve the upstream attested flag as a source assertion, not independent proof. A missing attestation is not proof that a sound is impossible.

Maintain a provenance record for each imported dataset: identifier, version/commit, checksum, source, permissions, review status and schema version. Distinguish original chart labels from normalized labels and editorial annotations. Each IPA mapping, language example, audio clip and educational explanation needs a source and review state (unreviewed, reviewed, disputed or unavailable). Support exact, approximate, ambiguous and absent mappings; never fabricate a one-to-one conversion. The designer reviews script semantics; qualified phonetic review may also be needed for linguistic claims. Do not imply endorsement by Canepari.

## 4. Architecture

```text
 Upstream CSV + fonts       Reviewed supplemental data
           |                          |
           +------ import/validate ---+
                         |
                  phonetics core
                  /      |      \
               GUI      CLI    project I/O
                |
        GTK4 + theme adapter
                |
        optional local audio backend
```

Suggested modules (internal initially, split into repositories only if justified):

| Module | Responsibility |
|---|---|
| core | Sound IDs, properties, indexing, comparison, mapping |
| import | Dataset validation, provenance, version handling |
| project | Document and dictionary persistence, migration |
| ui | GTK views, actions, selection and accessibility |
| theme | Desktop settings, theme discovery and CSS |
| audio | Optional playback and recording, device errors |
| cli | Headless inspection and validated conversion |

Keep UI state separate from linguistic records. Load immutable datasets once; use indexed lookups and shared views rather than copying whole tables. Use explicit ownership for imported strings and audio buffers. Background work must not block the GTK event loop; marshal UI updates to the main thread. Cancel outstanding jobs on close.

## 5. Data model

Logical fields below are proposed internal contracts, not claims about CSV columns.

- Dataset: stable namespace, revision, schema, provenance, review status.
- Sound: dataset-scoped ID, original grid coordinates, codepoint, typing code, raw labels, normalized properties (optional), attestation assertion.
- Properties: place, manner, voicing and extensible additional dimensions; represent unknown and not applicable separately. Do not force vowels or complex sounds into consonant-only fields.
- Mapping: sound ID, IPA sequence, relation, source, review status and notes; allow multiple mappings and multiple codepoints.
- Example: language identifier, spelling, transcription, context, source and permission.
- Audio: local asset reference, speaker/context metadata where consent permits, format, source, permission and review status.

IDs must not silently change meaning across revisions. Persist dataset revision alongside IDs and glyph text. Migration requires an explicit verified mapping; retain original data if unresolved. Validate UTF-8, scalar ranges, duplicate keys, CSV quoting, references and size limits. Report row/field diagnostics; reject corrupt imports transactionally. Never execute imported content or fetch remote assets implicitly.

## 6. Desktop experience

```text
+------------------------------------------------------------------+
| File  Edit  View  Tools  Help                                     |
| [Open] [Save] [Copy] [Compare]                     [Search...]    |
+----------------+-------------------------------------------------+
| Sound explorer | Place [Bilabial v]   Manner [Plosive v]          |
| Sound atlas    | Voicing [Voiceless | Voiced]                     |
| Transcription  |                                                 |
| Dictionary     |  RE_iO glyph       IPA equivalent / status      |
| Practice       |  Properties        Articulation explanation    |
| Recordings     |  Related sounds    [Play reference]             |
+----------------+-------------------------------------------------+
| Dataset revision | Review status | Selection                     |
+------------------------------------------------------------------+
```

Use native GTK widgets, conventional menu bar, keyboard shortcuts, optional toolbar, resizable sidebar and status area. Avoid mandatory hamburger navigation and custom client-side title bars; prefer normal window-manager decorations where supported. Use consistent DKDE spacing, icon conventions, dialog layout and typography. Inspect current DKDE implementation before choosing exact integration APIs. Provide keyboard traversal, visible focus, accessible names, scalable text, high contrast and non-color status indicators. Screen readers should receive meaningful sound descriptions instead of only private-use glyphs. Keep beginner explanations separate from expert details.

### 6.1 Theming

Follow GTK system theme by default, including light/dark preference, UI font and icon theme. Provide explicit system/light/dark/custom choices and preview/reset controls. Investigate DKDE theme formats, settings and CSS loading before implementation; reuse documented compatible mechanisms rather than inventing an incompatible format. If no stable interface exists, document an adapter and its limitations. App-specific CSS must use scoped classes and semantic colors; no hardcoded palette in functional widgets. Preserve glyph contrast and distinguish phonetic font from UI font. Custom theme files are local data, never executable code. Invalid themes fall back safely with diagnostics. Store settings in XDG config locations, use TOML for app-owned configuration unless a documented integration requires otherwise. Precedence: built-in defaults, system/DKDE settings, explicit application overrides, temporary session preview. Verify live theme switching where supported; document restart requirements otherwise. Test outside DKDE and with missing theme assets.

## 7. Functional requirements

### 7.1 Sound explorer (MVP)

Import a local dataset and select sounds by place, manner, voicing or other available properties. Show matching glyph, typing code, original labels, reviewed IPA if available, source and review status. Search by label, codepoint, typing code or mapped IPA. Filter attested-marked/all/unknown. Compare two sounds side by side and highlight differing properties. Changing one dimension must preserve other dimensions where possible; show no-match or multiple-match states rather than guessing. Offer copy of glyph, IPA (if mapped) and human-readable description. If the font is absent, show a clear diagnostic and usable textual fallback, not unexplained tofu. Use an authorized matching font revision and check glyph coverage.

### 7.2 Sound atlas

Browsable grid and property-based navigation; accessible list alternative. Explain articulation with reviewed text and optionally licensed diagrams. Show related sounds, examples, reference recordings and citations when available. Missing material must remain visibly missing. Do not synthesize claims from chart geometry. Distinguish source attestation from review status.

### 7.3 Transcription workspace

Parallel ordinary text, IPA and RE_iO tracks with manual alignment by token or segment. Support glyph insertion via explorer and typing codes, undo/redo, search, selection, clipboard and save/open. Do not promise automatic orthography-to-phonetics conversion. Convert only validated mappings; present ambiguous choices and retain unmapped segments. Preserve combining marks and user input; avoid destructive Unicode normalization. Native project format is versioned UTF-8 JSON (proposed); include dataset revision, tracks, alignment, metadata and unresolved entries. Export plain text and structured JSON; CSV where meaningful. Warn that PUA text requires matching font; later PDF export may embed fonts only with permission. Save atomically and preserve original on failure. Prompt before discarding unsaved work.

### 7.4 Dictionary

Local searchable entries with headword, language, multiple pronunciations, gloss, notes and source. Allow user-created entries distinct from reviewed data. Import/export with preview, duplicate handling and validation; never overwrite silently. Start with simple storage; adopt SQLite only if measured requirements justify it. Keep format portable and document backups.

### 7.5 Practice and audio

Provide sound identification, property comparison and glyph construction exercises based on reviewed material. Explain answers and allow retry; no invented scoring of pronunciation. Play licensed local reference clips; optional microphone recording with explicit user action, visible recording state, stop/cancel, playback and delete. No background capture or upload. Store recordings only with user consent; document location and retention. Handle absent devices, permission denial and unsupported formats gracefully. No clinical diagnosis or automatic accuracy claims.

### 7.6 Later research tools

Waveform/spectrogram views, acoustic measurements, batch conversion and language-specific pronunciation engines are optional later milestones. Evaluate accuracy and licenses separately. No automatic speech recognition, synthesis or medical claims in initial scope.

## 8. CLI and integration

Proposed executable `reio-studio` launches GUI; optional `reio-cli` exposes dataset validate, sound lookup/list and mapping/export operations. Exact syntax to be approved and documented before stabilization. Both support help/version without display or network where applicable. CLI structured output must have versioned schema, UTF-8, deterministic ordering and diagnostics on stderr. Return nonzero on invalid input or failed conversion; distinguish partial results. Install desktop entry, icon, manual pages and offline help; use standard XDG paths and never require root for normal operation. Do not alter DKDE configuration or system fonts without explicit user action.

## 9. Quality, safety and acceptance

- Core tests run headless using synthetic fixtures; add authorized upstream fixtures when available.
- Validate malformed CSV, duplicates, unknown properties, missing glyphs, ambiguous mappings, invalid Unicode and revision mismatches.
- Test round trips, atomic save failures, migration, undo/redo, clipboard and exports; verify no silent data loss.
- Test GTK startup, keyboard-only navigation, scaling, missing fonts, theme fallback and system theme changes on Wayland and X11.
- Test offline with network disabled and no DKDE session. Verify recording permissions and no unintended network access.
- Bound import sizes, audio duration and allocations; do not trust paths in imported projects. Prevent path traversal and unintended writes.
- Measure startup, idle RSS, CPU and search latency on a documented low-resource Linux machine. Establish budgets with owner after baseline; no fabricated benchmarks. Avoid polling and unnecessary background services.
- Package smoke test includes help, man pages, asset discovery and clean uninstall without deleting user data.

## 10. Milestones and gates

0. Confirm rights, upstream revision, data semantics, toolkit versions and DKDE theme interface. Build synthetic fixtures and architecture notes.
1. Core import/validation, glyph rendering, explorer/search/compare, theme integration, offline help. Acceptance: beginner can find and compare a sound without knowing IPA; missing data is explicit.
2. Atlas and reviewed mappings; demonstrate related sounds and provenance.
3. Transcription, persistence, export and dictionary; demonstrate lossless save/reopen and ambiguity handling.
4. Reviewed exercises and optional local audio; demonstrate recording controls and offline playback.
5. Packaging, portability evaluation and optional acoustic tools.

Each milestone requires passing relevant tests, documentation updates and a demonstration. Do not advance by replacing unimplemented features with fake data presented as real.

## 11. Open decisions

Owner approval required for exact toolchain, application license, asset permissions, stable theme interface, audio backend, final storage schema, CLI syntax and performance budgets. Confirm script designer's preferred terminology and review workflow. Proposed architecture is intentionally modular but does not require separate repositories.

## References

- https://github.com/BearzRobotics/reio-script
- https://github.com/BearzRobotics/dkde
- https://docs.gtk.org/gtk4/
- https://specifications.freedesktop.org/basedir-spec/latest/
- https://www.unicode.org/ (consult relevant Unicode version and PUA guidance)
