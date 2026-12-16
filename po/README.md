# Translating RE_iO Studio

The program shows English unless a catalog for your language is installed. The full guide, including how the program chooses a language and where it looks for catalogs, is `docs/translating.md`; this page is the short translator's version.

1. Copy the template: `cp po/reio-studio.pot po/de.po` (use your language code: `de`, `fr`, `pt_BR`, `ja`, `zh_CN` ...).
2. Fill in the `msgstr` lines with Poedit, Weblate or a text editor. Keep `{name}` placeholders exactly as they are (you may move them: `{n} sounds in {place}` can become `in {place}: {n}`); keep `\n` line breaks; leave a `msgstr` empty if you are not sure (the English text is then shown). Do not translate typing codes (`a111`), code points (`U+E000`) or file names.
3. Make the catalog: `python3 tools/i18n.py compile de`. It writes `data/locale/de/LC_MESSAGES/reio-studio.mo`.
4. Try it without installing: `LANGUAGE=de REIO_STUDIO_DATA_DIR=$PWD/data zig-out/bin/reio-studio` (Windows: set `LANGUAGE`, and put `locale\de\LC_MESSAGES\reio-studio.mo` next to `reio-studio.exe`).

`python3 tools/i18n.py check` shows how much of each language is done. Nothing needs gettext installed except `tools/i18n.py update`, which uses `msgmerge`.
