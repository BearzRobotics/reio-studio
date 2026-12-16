# Translating RE_iO Studio

Status as of 2026-12-15: **the program can be translated, but no translation exists.** It shows English everywhere until someone supplies a catalog. The short translator's guide is `po/README.md`; this page describes how it works and what is and is not covered.

## How it works (modelled on DKDE)

DKDE's system is the model: ordinary GNU message catalogs (`.mo`) read by the program itself, with no gettext library and no dependency. Interface strings are marked in the source as `tr("English text")`; a Python tool extracts them into a template, merges the template into per-language `.po` files, and compiles those into `.mo` files. The code is `src/app/i18n.zig` (and `plural.zig`, the plural-form rules from the catalog header).

- **Marking.** `tr("text")` takes one plain string literal and returns the translation, or the English text when there is none. Strings with values in them use named placeholders, `i18n.fmt(&buf, tr("{n} sounds in {place}"), .{ .n = 5, .place = name })`, so a translator can reorder them. `trn(one, many, n)` handles plural forms (not used yet: the interface avoids counted nouns where it can).
- **Template and catalogs.** `python3 tools/i18n.py extract` writes `po/reio-studio.pot`; copy it to `po/<lang>.po`; `python3 tools/i18n.py compile <lang>` writes `data/locale/<lang>/LC_MESSAGES/reio-studio.mo`; `check` reports coverage; `update` merges a new template into existing `.po` files (needs `msgmerge`).
- **Finding catalogs.** In order: `$REIO_STUDIO_DATA_DIR/locale`, `locale` beside the program, `../share/reio-studio/locale` beside the program, then `reio-studio/locale` in each `$XDG_DATA_DIRS` folder. `zig build --prefix P` installs `data/locale` to `P/share/reio-studio/locale`; the Windows zip carries `locale\` next to the executable.
- **Choosing the language.** `LANGUAGE` (a colon-separated preference list), else `LC_ALL`, `LC_MESSAGES`, `LANG`; `C`/`POSIX` mean English; `pt_BR` falls back to `pt`. On Windows, when none of these is set, the Windows display language is used (not verified on Windows). There is no setting in the window or in `config.toml`.
- **Failure.** A missing, damaged or oversized (over 16 MiB) catalog leaves the program in English; a damaged one is reported once on standard error. Tests cover lookup, byte order, damaged and random input, plural forms, placeholders and the language rules.

## What is covered

The window: tab names, labels, buttons, tooltips, notes, status lines and in-window error messages in all seven tabs. Placeholder values come from the data and are never translated: sound names, place, manner and voicing labels (dataset fields), typing codes, code points, file names.

## What is not covered

- **Command-line text**: `--help`, `--version` and `reio-cli` output, and standard-error diagnostics, stay English.
- **Documentation and manual pages** stay English.
- **Dataset fields** (place and manner names, voicing labels) come from the upstream CSV in English. Translating them would need reviewed terminology; do not invent it.
- **Operating-system dialogs** (file chooser buttons) use GTK's own translations when GTK's locale files are installed; the Windows zip does not carry them (`tools/windows/package.py` copies none; not tested in a running window).
- Right-to-left layout and locale-specific number formatting have not been looked at.

## Rules for translators and maintainers

Translations come from people who speak the language. Do not machine-translate into a shipped catalog, and do not ship placeholder catalogs. Settle the script's own terms (sound, glyph, attested) with the script's designer before translating them. A new or changed `tr()` string changes the template: run `extract`, then `update` for each language, and note it in the change.
