# RE_iO Studio — Documentation quality standard

Documentation is a deliverable, not an afterthought. Users should be able to learn, operate, configure, troubleshoot and recover the application offline. MUST is mandatory; SHOULD is recommended. Describe actual behavior separately from planned features.

## Evidence and depth

Before documenting, inspect entry points, argument parsing, UI actions, configuration, persistence, errors, platform branches, tests and installation. Verify examples against implementation. For every feature explain purpose, prerequisites, steps, inputs, defaults, constraints, output, side effects, failure modes and recovery where applicable. Do not merely restate a feature name. Scale detail to complexity; preserve useful existing explanations. Never change code solely to match documentation without authorization.

## Required documentation structure

- `docs/manpages/`: command, configuration and format references. Read the existing `template.md` first; follow its structure and expand when necessary. Do not overwrite it or treat illustrative values as actual behavior.
- `docs/architecture.md`: actual module boundaries, ownership, data flow and interfaces.
- `docs/decisions/`: dated significant decisions, alternatives, rationale and consequences.
- `docs/user/`: getting started, sound explorer, atlas, transcription, dictionary, practice, audio, theming and troubleshooting as features become available.
- `docs/data/`: dataset schema, provenance, review workflow, mapping limitations, migration and asset permissions.
- `docs/build.md`: exact toolchain, dependencies, offline build, tests, installation and packaging.

## Manuals and command-line help

Every public executable must provide `-h` and `--help` (and contextual subcommand help where relevant). Document usage, operands, options and aliases, accepted values, units, defaults, scope, ordering, examples and manual references. Explicit help must succeed on stdout without opening a GUI, contacting the network or modifying files. Invalid usage produces actionable stderr diagnostics and nonzero status. Help must remain readable without ANSI color and when redirected or viewed on narrow terminals.

Manual pages cover public interfaces completely: options, exit codes, environment, files, config keys, stdin/stdout/stderr, encoding, compatibility, security and partial failures. Use sections 1 (commands), 3 (library interfaces), 5 (formats) and 7 (overview) where appropriate. Cross-reference related pages. Document actual configuration discovery, precedence, types, validation, reload and migration; include working examples. For JSON/CSV specify schema, nullability, encoding, ordering, escaping, versioning and error behavior.

## GUI and educational documentation

Provide task-oriented tutorials with exact menu/action names, keyboard alternatives, expected results and common errors. Explain articulatory terminology in plain language before specialist detail. Distinguish phonetic and phonemic transcription where relevant. Clearly label draft, reviewed, disputed and missing content. Cite the source and revision for mappings and examples; distinguish the designer's script from the underlying phonetic classification. Never use generated explanations as evidence. Include a glossary and synonyms for offline fuzzy search (e.g. pronunciation, glyph, articulation, transcription, voicing). Explain PUA font requirements, missing glyphs, dataset mismatches and safe export. Explain how to install or select authorized local assets without assuming redistribution rights.

## Themes, privacy and recovery

Document theme discovery, system inheritance, override precedence, CSS scope, supported DKDE compatibility, preview/reset, fallback and restart requirements. Provide verified examples only. Explain project storage, backups, atomic saves, migration, recording permissions, local audio paths and deletion. For significant errors include actual message or stable identifier, cause, diagnostic steps, remedy, retry safety and cleanup. Warn before destructive actions. Do not advise deleting user data as a default fix.

## Diagrams and examples

Use fenced ASCII diagrams when they clarify module relationships, file layouts, data flow, state transitions, articulation properties or configuration precedence. Aim for 80 columns; label arrows and explain diagrams in prose. Images may supplement but not replace accessible text. Example:

```text
 User selection -> sound lookup -> mapping status -> glyph + text
                        |               |
                        |               +-> ambiguity / missing
                        +-> dataset revision and provenance
```

This is illustrative; update diagrams to match implemented architecture. Use realistic examples, state prerequisites and expected outcomes, identify placeholders, and verify commands. Never fabricate measurements or show invented phonetic mappings as real.

## Verification before completion

Check coverage against public commands, UI actions and config schema. Compare help and manuals with parser behavior. Verify links, examples, offline readability and accessibility. Update affected docs in the same change as behavior. Record any untested examples, unavailable sources and unsupported features. Do not claim compliance or completeness without evidence.

Reference inspiration: https://github.com/BearzRobotics/dkde/blob/master/ai/DOCUMENTATION.md . The existing local manpage template remains authoritative for formatting.
