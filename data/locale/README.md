# Compiled translation catalogs

`LANG/LC_MESSAGES/reio-studio.mo` files go here; `tools/i18n.py compile LANG` writes them from `po/LANG.po`. `zig build --prefix P` installs this folder as `P/share/reio-studio/locale/`, and the Windows and Linux packages carry it. No translation exists yet, so this folder holds only this note. See `docs/translating.md`.
