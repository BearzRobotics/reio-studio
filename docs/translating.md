# Translating RE_iO Studio

Status as of 2026-12-15: **groundwork only.** The program has a translation loader but no translated text, and its interface strings are not yet marked for translation. It shows English everywhere. This page describes the system that exists and what is still to do, so no one mistakes it for finished.

## The design (copied from DKDE)

DKDE's translation system is the model (`src/common/i18n.zig` and `tools/i18n.py` in the dkde repository): ordinary GNU message catalogs (`.mo`), read by the program itself with no gettext library, strings marked `tr("...")` in the source, a Python tool that extracts a template (`.pot`), merges it into per-language `.po` files and compiles them. The code is `src/app/i18n.zig` (and `plural.zig`, the plural-form rules from the catalog header).

## What works now

- `i18n.init` runs at start-up and looks for `locale/<language>/LC_MESSAGES/reio-studio.mo` in, in order: `$REIO_STUDIO_DATA_DIR`, the program's own folder, `<program folder>/../share/reio-studio`, then `reio-studio` in each `$XDG_DATA_DIRS` folder.
- The language comes from `LC_ALL`, `LC_MESSAGES` or `LANG` (first set), with `LANGUAGE` as a preference list; `C` and `POSIX` mean English; `pt_BR` falls back to `pt`. On Windows, when those are all unset, the Windows display language is used (not verified on Windows).
- A damaged catalog is ignored with a message on standard error; the program stays in English. Catalogs over 16 MiB are refused. Unit tests cover lookup, byte order, damaged and random input, plural forms and the language rules.

## Not done yet

- Marking the interface strings with `tr()` (about 100 fixed strings and 75 formatted ones, which need the `{name}` fill method), the extraction tool (`tools/i18n.py`), the template (`po/reio-studio.pot`), installation of catalogs, and a translator guide.
- No translation exists. None will be written by the maintainers' tooling: translations must come from people who know the language, and the script's own terminology should be settled with the designer first.
- Documentation and manual pages stay in English.
