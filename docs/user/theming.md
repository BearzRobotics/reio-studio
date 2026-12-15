# Theming

## What the program does

RE_iO Studio follows the **GTK system theme**. It does not read DKDE files, does not parse any colour scheme, and does not write any theme or desktop setting. Colours, light or dark mode, fonts and icons come from GTK.

```text
 GTK settings / theme  --->  RE_iO Studio window
 (system, user, or DKDE export)       ^
                                      |
        application CSS (font family only, see below)
```

## Where the theme comes from, in order

1. The `GTK_THEME` environment variable, if set when the program starts (standard GTK behaviour; for example `GTK_THEME=Adwaita:dark reio-studio`). Not tested here.
2. Your user GTK settings: `~/.config/gtk-4.0/settings.ini` and `~/.config/gtk-4.0/gtk.css`.
3. The system default theme.

## DKDE users

DKDE writes `gtk-4.0/settings.ini` and `gtk.css` for other programs only when `export-toolkits = true` is set in `[appearance]` of `~/.config/dkde/dkde.toml`. With that on, RE_iO Studio follows DKDE like any GTK4 program. With it off, it uses the ordinary GTK theme. RE_iO Studio never writes those files: DKDE overwrites them. DKDE's own `@dkde_*` colour variables are not used. Source: `docs/decisions/2026-12-14-dkde-theme-interface.md`.

## Program CSS (scope)

The program loads two small rules at application priority, for this display only:

- `entry.reio-glyph`: the RE_iO track entries use the "RE_iO Script" font at 150% size.
- `textview.reio-glyph-area`: the Dictionary pronunciation box uses "RE_iO Script" then a sans-serif fallback at 125%.

Nothing else is styled. There is no preview, reset or in-program theme override.

## Restart and live changes

No restart option is needed or offered: the program holds no theme settings. Whether a running window follows a live light/dark switch was not tested.

## Fallback

If the "RE_iO Script" font cannot be registered, glyphs show as empty boxes and the Explorer says so. See `troubleshooting.md`.
